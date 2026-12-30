import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/sale.dart';

/// Contract for sales checkout, receipt lookup, history, and voiding (FR-06..FR-09).
abstract interface class SalesRepository {
  Future<Sale> completeSale(CompleteSaleRequest request);

  Future<List<Sale>> fetchSales({String? cashierId, int limit = 200});

  Future<Sale> voidSale({required String saleId, required String reason});
}

/// Supabase-backed implementation of [SalesRepository].
class SupabaseSalesRepository implements SalesRepository {
  SupabaseSalesRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<Sale> completeSale(CompleteSaleRequest request) async {
    final result = await _client.rpc(
      'complete_sale',
      params: {
        'p_items': request.items
            .map(
              (item) => {
                'medicine_id': item.medicineId,
                'quantity': item.quantity,
              },
            )
            .toList(),
        'p_payment_method': request.paymentMethod.dbValue,
        'p_cash_received': double.parse(request.cashReceived.toStringAsFixed(2)),
        'p_card_amount': double.parse(request.cardAmount.toStringAsFixed(2)),
        'p_card_reference': request.cardReference.trim(),
        'p_discount_amount':
            double.parse(request.discountAmount.toStringAsFixed(2)),
        'p_tax_rate': double.parse(request.taxRate.toStringAsFixed(2)),
        'p_customer_name': request.customerName.trim().isEmpty
            ? 'Walk-in Customer'
            : request.customerName.trim(),
        'p_customer_phone': request.customerPhone.trim(),
        'p_notes': request.notes.trim(),
      },
    );

    if (result is! Map) {
      throw StateError('Unexpected response from complete_sale RPC.');
    }
    return Sale.fromJson(Map<String, dynamic>.from(result));
  }

  @override
  Future<List<Sale>> fetchSales({String? cashierId, int limit = 200}) async {
    var query = _client
        .from('sales')
        .select(
          '*, sale_items(*), voided_by_user:users!sales_voided_by_fkey(full_name)',
        );
    if (cashierId != null && cashierId.isNotEmpty) {
      query = query.eq('cashier_id', cashierId);
    }
    final rows = await query
        .order('created_at', ascending: false)
        .limit(limit);

    return (rows as List<dynamic>)
        .map((row) => Sale.fromJson(Map<String, dynamic>.from(row as Map)))
        .toList();
  }

  @override
  Future<Sale> voidSale({
    required String saleId,
    required String reason,
  }) async {
    final result = await _client.rpc(
      'void_sale',
      params: {
        'p_sale_id': saleId,
        'p_reason': reason.trim(),
      },
    );

    if (result is! Map) {
      throw StateError('Unexpected response from void_sale RPC.');
    }
    return Sale.fromJson(Map<String, dynamic>.from(result));
  }
}
