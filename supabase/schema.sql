-- ============================================================================
-- Pharmacy POS & Inventory Management System
-- Supabase PostgreSQL Schema, Triggers, Helper Functions & RLS Policies
-- ============================================================================
-- Run this script in the Supabase SQL Editor (Dashboard -> SQL Editor -> New query).

-- 1. Role Enum ---------------------------------------------------------------
do $$
begin
  if not exists (select 1 from pg_type where typname = 'user_role') then
    create type public.user_role as enum ('cashier', 'admin', 'supervisor');
  end if;
end
$$;

alter type public.user_role add value if not exists 'supervisor';

-- 2. User Profiles Table -----------------------------------------------------
create table if not exists public.users (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '',
  email text not null unique,
  role public.user_role not null default 'cashier',
  is_active boolean not null default true,
  last_login_at timestamptz,
  created_at timestamptz not null default now()
);

comment on table public.users is 'Application user profiles linked 1:1 with auth.users.';

-- 3. Activity Logs Table -----------------------------------------------------
create table if not exists public.activity_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references public.users(id) on delete set null,
  action text not null,
  table_name text,
  record_id text,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

create index if not exists idx_activity_logs_user_id
  on public.activity_logs(user_id);

create index if not exists idx_activity_logs_created_at
  on public.activity_logs(created_at desc);

comment on table public.activity_logs is 'Audit trail for authentication and POS/inventory events.';

-- 4. Helper SQL Functions (used by RLS policies) -----------------------------
-- SECURITY DEFINER avoids recursive RLS evaluation on public.users.
create or replace function public.get_my_role()
returns public.user_role
language sql
stable
security definer
set search_path = public
as $$
  select role
  from public.users
  where id = auth.uid();
$$;

create or replace function public.is_active_user()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select is_active from public.users where id = auth.uid()),
    false
  );
$$;

revoke all on function public.get_my_role() from public;
grant execute on function public.get_my_role() to authenticated;

revoke all on function public.is_active_user() from public;
grant execute on function public.is_active_user() to authenticated;

-- 5. Trigger: Auto-create public.users row when auth.users row is created ----
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_role public.user_role := 'cashier';
  v_raw_role text;
  v_full_name text;
begin
  v_raw_role := lower(coalesce(new.raw_user_meta_data ->> 'role', 'cashier'));
  if v_raw_role in ('cashier', 'admin', 'supervisor') then
    v_role := v_raw_role::public.user_role;
  end if;

  v_full_name := coalesce(
    nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''),
    split_part(coalesce(new.email, ''), '@', 1),
    'Staff User'
  );

  insert into public.users (id, full_name, email, role, is_active)
  values (new.id, v_full_name, coalesce(new.email, ''), v_role, true)
  on conflict (id) do update
    set email = excluded.email;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row
  execute function public.handle_new_user();

-- Backfill profiles for auth users created before the profile trigger existed.
insert into public.users (id, full_name, email, role, is_active)
select
  au.id,
  coalesce(
    nullif(trim(au.raw_user_meta_data ->> 'full_name'), ''),
    split_part(coalesce(au.email, ''), '@', 1),
    'Staff User'
  ),
  coalesce(au.email, ''),
  'cashier'::public.user_role,
  true
from auth.users au
where not exists (
  select 1
  from public.users u
  where u.id = au.id
)
on conflict (id) do nothing;

-- Security guard: prevent non-admins from escalating their own role/status.
create or replace function public.protect_user_privilege_columns()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  -- Allow service_role / SQL editor (auth.uid() is null) or active admins.
  if auth.uid() is not null
     and public.get_my_role() is distinct from 'admin' then
    if new.role is distinct from old.role
       or new.is_active is distinct from old.is_active
       or new.email is distinct from old.email
       or new.id is distinct from old.id then
      raise exception 'Only administrators may modify role, status, or identity fields.';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_protect_user_privilege_columns on public.users;
create trigger trg_protect_user_privilege_columns
  before update on public.users
  for each row
  execute function public.protect_user_privilege_columns();

-- 6. Row Level Security (RLS) Policies ---------------------------------------
alter table public.users enable row level security;
alter table public.activity_logs enable row level security;

-- Clean existing policies for idempotent re-runs
drop policy if exists "Users can read own profile" on public.users;
drop policy if exists "Supervisors and admins can read all users" on public.users;
drop policy if exists "Only active admins can insert users" on public.users;
drop policy if exists "Only active admins can update users" on public.users;
drop policy if exists "Active users can update own login timestamp" on public.users;
drop policy if exists "Only active admins can delete users" on public.users;

-- Any logged-in user can read their own row (allows disabled check on login).
create policy "Users can read own profile"
  on public.users
  for select
  to authenticated
  using (auth.uid() = id);

-- Only active supervisors and admins can read all users (supervisor is read-only).
create policy "Supervisors and admins can read all users"
  on public.users
  for select
  to authenticated
  using (
    public.is_active_user()
    and public.get_my_role() in ('admin', 'supervisor')
  );

-- Only active admins can insert, update, or delete other users.
create policy "Only active admins can insert users"
  on public.users
  for insert
  to authenticated
  with check (
    public.is_active_user()
    and public.get_my_role() = 'admin'
  );

create policy "Only active admins can update users"
  on public.users
  for update
  to authenticated
  using (
    public.is_active_user()
    and public.get_my_role() = 'admin'
  )
  with check (
    public.is_active_user()
    and public.get_my_role() = 'admin'
  );

-- Active users may update their own row (protected by trg_protect_user_privilege_columns
-- so only non-privileged fields like last_login_at / full_name can be updated).
create policy "Active users can update own login timestamp"
  on public.users
  for update
  to authenticated
  using (
    auth.uid() = id
    and public.is_active_user()
  )
  with check (
    auth.uid() = id
    and public.is_active_user()
  );

create policy "Only active admins can delete users"
  on public.users
  for delete
  to authenticated
  using (
    public.is_active_user()
    and public.get_my_role() = 'admin'
  );

-- Activity Logs RLS Policies (strictly active users only)
drop policy if exists "Active users can read own activity logs" on public.activity_logs;
drop policy if exists "Active admins and supervisors can read all logs" on public.activity_logs;
drop policy if exists "Active users can insert own activity logs" on public.activity_logs;

create policy "Active users can read own activity logs"
  on public.activity_logs
  for select
  to authenticated
  using (
    public.is_active_user()
    and auth.uid() = user_id
  );

create policy "Active admins and supervisors can read all logs"
  on public.activity_logs
  for select
  to authenticated
  using (
    public.is_active_user()
    and public.get_my_role() in ('admin', 'supervisor')
  );

create policy "Active users can insert own activity logs"
  on public.activity_logs
  for insert
  to authenticated
  with check (
    public.is_active_user()
    and auth.uid() = user_id
  );

-- 7. Seed Default Admin User -------------------------------------------------
-- IMPORTANT:
-- Do NOT insert directly into auth.users with fake hashes when using Supabase Auth
-- unless using Supabase's Auth Admin API or Dashboard, because GoTrue expects valid
-- instance/token/identity metadata.
--
-- Recommended steps in Supabase Dashboard:
--   1. Go to Authentication -> Users -> "Add user" -> "Create new user".
--   2. Enter email (e.g. admin@pharmacypos.lk) and a strong password, check "Auto Confirm User".
--   3. The trigger `on_auth_user_created` automatically inserts a row into `public.users`.
--   4. Run the statement below (replacing the email) to promote that user to 'admin':
--
-- update public.users
-- set role = 'admin',
--     full_name = 'System Administrator',
--     is_active = true
-- where email = 'admin@pharmacypos.lk';

-- ============================================================================
-- 8. Pharmacy Settings Table (FR-02, FR-07)
-- ============================================================================
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create table if not exists public.pharmacy_settings (
  id integer primary key default 1 check (id = 1),
  pharmacy_name text not null default 'PharmaCare POS',
  pharmacy_address text not null default '123 Galle Road, Colombo 03',
  pharmacy_phone text not null default '+94 11 234 5678',
  receipt_footer text not null default 'Thank you for choosing PharmaCare! Wishing you good health.',
  currency_symbol text not null default 'LKR ',
  tax_rate numeric(5, 2) not null default 0.00 check (tax_rate >= 0 and tax_rate <= 100),
  low_stock_threshold integer not null default 10 check (low_stock_threshold >= 0),
  updated_at timestamptz not null default now(),
  updated_by uuid references public.users(id) on delete set null
);

drop trigger if exists trg_pharmacy_settings_updated_at on public.pharmacy_settings;
create trigger trg_pharmacy_settings_updated_at
  before update on public.pharmacy_settings
  for each row
  execute function public.set_updated_at();

insert into public.pharmacy_settings (id)
values (1)
on conflict (id) do nothing;

alter table public.pharmacy_settings enable row level security;

drop policy if exists "Active users can read pharmacy settings" on public.pharmacy_settings;
drop policy if exists "Only active admins can update pharmacy settings" on public.pharmacy_settings;

create policy "Active users can read pharmacy settings"
  on public.pharmacy_settings
  for select
  to authenticated
  using (public.is_active_user());

create policy "Only active admins can update pharmacy settings"
  on public.pharmacy_settings
  for update
  to authenticated
  using (
    public.is_active_user()
    and public.get_my_role() = 'admin'
  )
  with check (
    public.is_active_user()
    and public.get_my_role() = 'admin'
  );

-- ============================================================================
-- 9. Medicines Inventory Table (FR-03, FR-04, FR-09, FR-10)
-- ============================================================================
create table if not exists public.medicines (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  generic_name text not null default '',
  category text not null default 'General',
  barcode text,
  dosage_form text not null default 'Tablet',
  strength text not null default '',
  manufacturer text not null default '',
  batch_number text not null default '',
  expiry_date date,
  unit_price numeric(12, 2) not null check (unit_price >= 0),
  cost_price numeric(12, 2) not null default 0 check (cost_price >= 0),
  stock_quantity integer not null default 0 check (stock_quantity >= 0),
  reorder_level integer not null default 10 check (reorder_level >= 0),
  requires_prescription boolean not null default false,
  is_active boolean not null default true,
  description text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by uuid references public.users(id) on delete set null
);

create index if not exists idx_medicines_name on public.medicines(name);
create index if not exists idx_medicines_category on public.medicines(category);
create index if not exists idx_medicines_is_active on public.medicines(is_active);
create unique index if not exists idx_medicines_barcode_unique
  on public.medicines(barcode)
  where barcode is not null and length(trim(barcode)) > 0;

drop trigger if exists trg_medicines_updated_at on public.medicines;
create trigger trg_medicines_updated_at
  before update on public.medicines
  for each row
  execute function public.set_updated_at();

alter table public.medicines enable row level security;

drop policy if exists "Active users can read medicines" on public.medicines;
drop policy if exists "Admins and supervisors can insert medicines" on public.medicines;
drop policy if exists "Admins and supervisors can update medicines" on public.medicines;
drop policy if exists "Only active admins can delete medicines" on public.medicines;

create policy "Active users can read medicines"
  on public.medicines
  for select
  to authenticated
  using (public.is_active_user());

create policy "Admins and supervisors can insert medicines"
  on public.medicines
  for insert
  to authenticated
  with check (
    public.is_active_user()
    and public.get_my_role() in ('admin', 'supervisor')
  );

create policy "Admins and supervisors can update medicines"
  on public.medicines
  for update
  to authenticated
  using (
    public.is_active_user()
    and public.get_my_role() in ('admin', 'supervisor')
  )
  with check (
    public.is_active_user()
    and public.get_my_role() in ('admin', 'supervisor')
  );

create policy "Only active admins can delete medicines"
  on public.medicines
  for delete
  to authenticated
  using (
    public.is_active_user()
    and public.get_my_role() = 'admin'
  );

-- ============================================================================
-- 10. Sales & Sale Items Tables (FR-05, FR-06, FR-07, FR-08, FR-09)
-- ============================================================================
create sequence if not exists public.receipt_seq start 1;

create table if not exists public.sales (
  id uuid primary key default gen_random_uuid(),
  receipt_number text not null unique,
  cashier_id uuid not null references public.users(id) on delete restrict,
  cashier_name text not null default '',
  customer_name text not null default 'Walk-in Customer',
  customer_phone text not null default '',
  subtotal numeric(12, 2) not null check (subtotal >= 0),
  discount_amount numeric(12, 2) not null default 0 check (discount_amount >= 0),
  tax_amount numeric(12, 2) not null default 0 check (tax_amount >= 0),
  total_amount numeric(12, 2) not null check (total_amount >= 0),
  payment_method text not null check (payment_method in ('cash', 'card', 'split')),
  cash_received numeric(12, 2) not null default 0 check (cash_received >= 0),
  card_amount numeric(12, 2) not null default 0 check (card_amount >= 0),
  change_amount numeric(12, 2) not null default 0 check (change_amount >= 0),
  card_reference text not null default '',
  status text not null default 'completed' check (status in ('completed', 'voided')),
  void_reason text,
  voided_by uuid references public.users(id) on delete set null,
  voided_at timestamptz,
  notes text not null default '',
  created_at timestamptz not null default now()
);

create index if not exists idx_sales_cashier_id on public.sales(cashier_id);
create index if not exists idx_sales_created_at on public.sales(created_at desc);
create index if not exists idx_sales_status on public.sales(status);

create table if not exists public.sale_items (
  id uuid primary key default gen_random_uuid(),
  sale_id uuid not null references public.sales(id) on delete cascade,
  medicine_id uuid references public.medicines(id) on delete set null,
  medicine_name text not null,
  generic_name text not null default '',
  barcode text not null default '',
  batch_number text not null default '',
  quantity integer not null check (quantity > 0),
  unit_price numeric(12, 2) not null check (unit_price >= 0),
  line_total numeric(12, 2) not null check (line_total >= 0),
  created_at timestamptz not null default now()
);

create index if not exists idx_sale_items_sale_id on public.sale_items(sale_id);
create index if not exists idx_sale_items_medicine_id on public.sale_items(medicine_id);

alter table public.sales enable row level security;
alter table public.sale_items enable row level security;

drop policy if exists "Cashiers can read own sales" on public.sales;
drop policy if exists "Admins and supervisors can read all sales" on public.sales;

create policy "Cashiers can read own sales"
  on public.sales
  for select
  to authenticated
  using (
    public.is_active_user()
    and cashier_id = auth.uid()
  );

create policy "Admins and supervisors can read all sales"
  on public.sales
  for select
  to authenticated
  using (
    public.is_active_user()
    and public.get_my_role() in ('admin', 'supervisor')
  );

drop policy if exists "Users can read accessible sale items" on public.sale_items;

create policy "Users can read accessible sale items"
  on public.sale_items
  for select
  to authenticated
  using (
    public.is_active_user()
    and exists (
      select 1
      from public.sales s
      where s.id = sale_id
        and (
          s.cashier_id = auth.uid()
          or public.get_my_role() in ('admin', 'supervisor')
        )
    )
  );

-- ============================================================================
-- 11. Atomic Checkout RPC (FR-05, FR-06, FR-07, FR-08, FR-09)
-- ============================================================================
create or replace function public.complete_sale(
  p_items jsonb,
  p_payment_method text,
  p_cash_received numeric default 0,
  p_card_amount numeric default 0,
  p_card_reference text default '',
  p_discount_amount numeric default 0,
  p_tax_rate numeric default 0,
  p_customer_name text default 'Walk-in Customer',
  p_customer_phone text default '',
  p_notes text default ''
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_role public.user_role;
  v_cashier_name text;
  v_line record;
  v_med public.medicines%rowtype;
  v_subtotal numeric(12, 2) := 0;
  v_discount numeric(12, 2) := round(greatest(coalesce(p_discount_amount, 0), 0), 2);
  v_tax_rate numeric(5, 2) := greatest(coalesce(p_tax_rate, 0), 0);
  v_taxable numeric(12, 2);
  v_tax numeric(12, 2);
  v_total numeric(12, 2);
  v_method text := lower(trim(coalesce(p_payment_method, '')));
  v_cash_received numeric(12, 2) := round(greatest(coalesce(p_cash_received, 0), 0), 2);
  v_card_amount numeric(12, 2) := round(greatest(coalesce(p_card_amount, 0), 0), 2);
  v_change numeric(12, 2) := 0;
  v_receipt_number text;
  v_sale public.sales%rowtype;
  v_items_json jsonb := '[]'::jsonb;
  v_line_total numeric(12, 2);
begin
  if v_user_id is null or not public.is_active_user() then
    raise exception 'Authentication required for an active staff account.';
  end if;

  v_role := public.get_my_role();
  if v_role not in ('cashier', 'admin') then
    raise exception 'Only cashiers and administrators may process POS sales.';
  end if;

  if v_method not in ('cash', 'card', 'split') then
    raise exception 'Unsupported payment method: %', p_payment_method;
  end if;

  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'Cart must contain at least one medicine item.';
  end if;

  -- Lock medicines in deterministic ID order and compute authoritative subtotal.
  for v_line in
    select
      (elem ->> 'medicine_id')::uuid as medicine_id,
      sum((elem ->> 'quantity')::integer) as quantity
    from jsonb_array_elements(p_items) as elem
    group by (elem ->> 'medicine_id')::uuid
    order by (elem ->> 'medicine_id')::uuid
  loop
    if v_line.quantity is null or v_line.quantity <= 0 then
      raise exception 'Item quantity must be greater than zero.';
    end if;

    select *
    into v_med
    from public.medicines
    where id = v_line.medicine_id
    for update;

    if not found then
      raise exception 'Medicine % not found.', v_line.medicine_id;
    end if;

    if not v_med.is_active then
      raise exception 'Medicine "%" is inactive and cannot be sold.', v_med.name;
    end if;

    if v_med.stock_quantity < v_line.quantity then
      raise exception 'Insufficient stock for "%" (available: %, requested: %).',
        v_med.name, v_med.stock_quantity, v_line.quantity;
    end if;

    v_subtotal := v_subtotal + round(v_med.unit_price * v_line.quantity, 2);
  end loop;

  if v_discount > v_subtotal then
    raise exception 'Discount cannot exceed subtotal.';
  end if;

  v_taxable := v_subtotal - v_discount;
  v_tax := round(v_taxable * v_tax_rate / 100.0, 2);
  v_total := round(v_taxable + v_tax, 2);

  if v_method = 'cash' then
    if v_cash_received < v_total then
      raise exception 'Cash received (%) is less than total amount (%).', v_cash_received, v_total;
    end if;
    v_card_amount := 0;
    v_change := round(v_cash_received - v_total, 2);
  elsif v_method = 'card' then
    if v_card_amount = 0 then
      v_card_amount := v_total;
    end if;
    if v_card_amount < v_total then
      raise exception 'Card amount (%) is less than total amount (%).', v_card_amount, v_total;
    end if;
    v_cash_received := 0;
    v_card_amount := v_total;
    v_change := 0;
  else
    if (v_cash_received + v_card_amount) < v_total then
      raise exception 'Combined cash and card payment is less than total amount.';
    end if;
    v_change := round(greatest((v_cash_received + v_card_amount) - v_total, 0), 2);
  end if;

  select coalesce(nullif(trim(full_name), ''), email)
  into v_cashier_name
  from public.users
  where id = v_user_id;

  v_receipt_number := 'RCP-' || to_char(now() at time zone 'UTC', 'YYYYMMDD')
    || '-' || lpad(nextval('public.receipt_seq')::text, 4, '0');

  insert into public.sales (
    receipt_number,
    cashier_id,
    cashier_name,
    customer_name,
    customer_phone,
    subtotal,
    discount_amount,
    tax_amount,
    total_amount,
    payment_method,
    cash_received,
    card_amount,
    change_amount,
    card_reference,
    status,
    notes
  )
  values (
    v_receipt_number,
    v_user_id,
    coalesce(v_cashier_name, ''),
    coalesce(nullif(trim(p_customer_name), ''), 'Walk-in Customer'),
    trim(coalesce(p_customer_phone, '')),
    v_subtotal,
    v_discount,
    v_tax,
    v_total,
    v_method,
    v_cash_received,
    v_card_amount,
    v_change,
    trim(coalesce(p_card_reference, '')),
    'completed',
    trim(coalesce(p_notes, ''))
  )
  returning * into v_sale;

  -- Insert line items and automatically reduce medicine stock quantities (FR-09).
  for v_line in
    select
      (elem ->> 'medicine_id')::uuid as medicine_id,
      sum((elem ->> 'quantity')::integer) as quantity
    from jsonb_array_elements(p_items) as elem
    group by (elem ->> 'medicine_id')::uuid
    order by (elem ->> 'medicine_id')::uuid
  loop
    select * into v_med from public.medicines where id = v_line.medicine_id;
    v_line_total := round(v_med.unit_price * v_line.quantity, 2);

    insert into public.sale_items (
      sale_id,
      medicine_id,
      medicine_name,
      generic_name,
      barcode,
      batch_number,
      quantity,
      unit_price,
      line_total
    )
    values (
      v_sale.id,
      v_med.id,
      v_med.name,
      v_med.generic_name,
      coalesce(v_med.barcode, ''),
      v_med.batch_number,
      v_line.quantity,
      v_med.unit_price,
      v_line_total
    );

    update public.medicines
    set stock_quantity = stock_quantity - v_line.quantity,
        updated_by = v_user_id
    where id = v_med.id;
  end loop;

  select coalesce(jsonb_agg(to_jsonb(si.*) order by si.created_at, si.medicine_name), '[]'::jsonb)
  into v_items_json
  from public.sale_items si
  where si.sale_id = v_sale.id;

  insert into public.activity_logs (user_id, action, table_name, record_id, details)
  values (
    v_user_id,
    'SALE_COMPLETED',
    'sales',
    v_sale.id::text,
    jsonb_build_object(
      'receipt_number', v_sale.receipt_number,
      'total_amount', v_sale.total_amount,
      'payment_method', v_sale.payment_method
    )
  );

  return to_jsonb(v_sale.*) || jsonb_build_object('items', v_items_json);
end;
$$;

revoke all on function public.complete_sale(jsonb, text, numeric, numeric, text, numeric, numeric, text, text, text) from public;
grant execute on function public.complete_sale(jsonb, text, numeric, numeric, text, numeric, numeric, text, text, text) to authenticated;

-- ============================================================================
-- 12. Atomic Void Sale RPC (FR-02, FR-08, FR-09)
-- ============================================================================
create or replace function public.void_sale(
  p_sale_id uuid,
  p_reason text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_role public.user_role;
  v_sale public.sales%rowtype;
  v_item record;
  v_items_json jsonb := '[]'::jsonb;
begin
  if v_user_id is null or not public.is_active_user() then
    raise exception 'Authentication required for an active staff account.';
  end if;

  v_role := public.get_my_role();
  if v_role not in ('admin', 'supervisor') then
    raise exception 'Only supervisors and administrators may void sales.';
  end if;

  if trim(coalesce(p_reason, '')) = '' then
    raise exception 'A void reason is required.';
  end if;

  select *
  into v_sale
  from public.sales
  where id = p_sale_id
  for update;

  if not found then
    raise exception 'Sale % not found.', p_sale_id;
  end if;

  if v_sale.status <> 'completed' then
    raise exception 'Only completed sales can be voided.';
  end if;

  for v_item in
    select medicine_id, quantity
    from public.sale_items
    where sale_id = v_sale.id
      and medicine_id is not null
  loop
    update public.medicines
    set stock_quantity = stock_quantity + v_item.quantity,
        updated_by = v_user_id
    where id = v_item.medicine_id;
  end loop;

  update public.sales
  set status = 'voided',
      void_reason = trim(p_reason),
      voided_by = v_user_id,
      voided_at = now()
  where id = v_sale.id
  returning * into v_sale;

  select coalesce(jsonb_agg(to_jsonb(si.*) order by si.created_at, si.medicine_name), '[]'::jsonb)
  into v_items_json
  from public.sale_items si
  where si.sale_id = v_sale.id;

  insert into public.activity_logs (user_id, action, table_name, record_id, details)
  values (
    v_user_id,
    'SALE_VOIDED',
    'sales',
    v_sale.id::text,
    jsonb_build_object(
      'receipt_number', v_sale.receipt_number,
      'reason', trim(p_reason)
    )
  );

  return to_jsonb(v_sale.*) || jsonb_build_object('items', v_items_json);
end;
$$;

revoke all on function public.void_sale(uuid, text) from public;
grant execute on function public.void_sale(uuid, text) to authenticated;

-- ============================================================================
-- 13. Sample Medicines Seed (inserted only if public.medicines is empty)
-- ============================================================================
insert into public.medicines (
  name,
  generic_name,
  category,
  barcode,
  dosage_form,
  strength,
  manufacturer,
  batch_number,
  expiry_date,
  unit_price,
  cost_price,
  stock_quantity,
  reorder_level,
  requires_prescription,
  description
)
select * from (
  values
    ('Panadol 500mg', 'Paracetamol', 'Analgesics', '8901234560011', 'Tablet', '500mg', 'GSK', 'PAN-2601', (current_date + interval '365 days')::date, 15.00, 9.50, 240, 30, false, 'Pain reliever and fever reducer (strip/tablet unit).'),
    ('Amoxil 500mg', 'Amoxicillin', 'Antibiotics', '8901234560028', 'Capsule', '500mg', 'GSK', 'AMX-2604', (current_date + interval '280 days')::date, 45.00, 31.00, 120, 25, true, 'Broad-spectrum penicillin antibiotic.'),
    ('Augmentin 625mg', 'Amoxicillin + Clavulanic Acid', 'Antibiotics', '8901234560035', 'Tablet', '625mg', 'GSK', 'AUG-2602', (current_date + interval '210 days')::date, 185.00, 140.00, 64, 15, true, 'Beta-lactamase inhibitor combination antibiotic.'),
    ('Cetirizine 10mg', 'Cetirizine Hydrochloride', 'Antihistamines', '8901234560042', 'Tablet', '10mg', 'SPC', 'CET-2611', (current_date + interval '420 days')::date, 12.00, 7.00, 180, 25, false, 'Non-drowsy antihistamine for allergies.'),
    ('Omeprazole 20mg', 'Omeprazole', 'Gastrointestinal', '8901234560059', 'Capsule', '20mg', 'AstraZeneca', 'OME-2608', (current_date + interval '300 days')::date, 32.00, 20.00, 95, 20, false, 'Proton pump inhibitor for acid reflux and gastritis.'),
    ('Metformin 500mg', 'Metformin Hydrochloride', 'Diabetes', '8901234560066', 'Tablet', '500mg', 'SPC', 'MET-2605', (current_date + interval '330 days')::date, 18.00, 11.00, 210, 40, true, 'First-line oral antihyperglycemic medication.'),
    ('Losartan 50mg', 'Losartan Potassium', 'Cardiovascular', '8901234560073', 'Tablet', '50mg', 'MSD', 'LOS-2603', (current_date + interval '240 days')::date, 38.00, 24.50, 88, 20, true, 'Angiotensin II receptor blocker for hypertension.'),
    ('Vitamin C 500mg', 'Ascorbic Acid', 'Vitamins', '8901234560080', 'Tablet', '500mg', 'Mega Lifesciences', 'VTC-2610', (current_date + interval '500 days')::date, 25.00, 15.00, 150, 20, false, 'Chewable immune support supplement.'),
    ('Ventolin Inhaler', 'Salbutamol', 'Respiratory', '8901234560097', 'Inhaler', '100mcg/dose', 'GSK', 'VEN-2607', (current_date + interval '190 days')::date, 1450.00, 1120.00, 14, 5, true, 'Metered-dose bronchodilator inhaler.'),
    ('ORS Sachet', 'Oral Rehydration Salts', 'Gastrointestinal', '8901234560103', 'Powder', '20.5g', 'SPC', 'ORS-2609', (current_date + interval '400 days')::date, 40.00, 25.00, 8, 15, false, 'Electrolyte replacement powder for dehydration.'),
    ('Betadine Solution 100ml', 'Povidone-Iodine', 'First Aid', '8901234560110', 'Solution', '10% w/v', 'Mundipharma', 'BET-2606', (current_date + interval '22 days')::date, 680.00, 490.00, 18, 8, false, 'Topical antiseptic solution for wound care.'),
    ('Ibuprofen 400mg', 'Ibuprofen', 'Analgesics', '8901234560127', 'Tablet', '400mg', 'SPC', 'IBU-2612', (current_date + interval '350 days')::date, 22.00, 13.50, 0, 20, false, 'NSAID anti-inflammatory and analgesic tablet.')
) as seed(
  name,
  generic_name,
  category,
  barcode,
  dosage_form,
  strength,
  manufacturer,
  batch_number,
  expiry_date,
  unit_price,
  cost_price,
  stock_quantity,
  reorder_level,
  requires_prescription,
  description
)
where not exists (select 1 from public.medicines);
