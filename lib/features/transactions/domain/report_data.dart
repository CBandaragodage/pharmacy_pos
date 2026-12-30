import '../../medicines/domain/medicine.dart';
import '../../pos/domain/sale.dart';

/// Time window filter used on the Reports & Analytics screen and PDF exports.
enum ReportPeriod {
  today('Today', 'Today', 'today'),
  week('7D', 'Last 7 Days', '7days'),
  month('30D', 'Last 30 Days', '30days'),
  all('All', 'All Time', 'all_time');

  const ReportPeriod(this.shortLabel, this.label, this.fileSlug);

  final String shortLabel;
  final String label;
  final String fileSlug;

  /// Returns `true` when [createdAt] falls inside this period relative to [now].
  bool includes(DateTime createdAt, {DateTime? now}) {
    final reference = now ?? DateTime.now();
    final local = createdAt.toLocal();
    return switch (this) {
      ReportPeriod.today => local.year == reference.year &&
          local.month == reference.month &&
          local.day == reference.day,
      ReportPeriod.week =>
        reference.difference(local) <= const Duration(days: 7),
      ReportPeriod.month =>
        reference.difference(local) <= const Duration(days: 30),
      ReportPeriod.all => true,
    };
  }
}

/// Separate report types that an administrator can export to PDF.
enum ReportSection {
  full('Reports & Analytics', 'report'),
  salesSummary('Sales & Revenue Report', 'sales_report'),
  topMedicines('Top Selling Medicines Report', 'top_medicines'),
  inventoryValuation('Inventory Valuation Report', 'inventory_valuation');

  const ReportSection(this.title, this.fileSlug);

  final String title;
  final String fileSlug;

  /// Whether this report depends on the selected sales date range.
  bool get isPeriodScoped => this != ReportSection.inventoryValuation;
}

/// Aggregated dispensing stats for a single medicine in a report period.
class TopMedicineStat {
  const TopMedicineStat({
    required this.name,
    required this.quantity,
    required this.revenue,
  });

  final String name;
  final int quantity;
  final double revenue;
}

/// Computed sales, payment method, and top-selling metrics for a [ReportPeriod].
class SalesReportMetrics {
  const SalesReportMetrics({
    required this.period,
    required this.scopedSales,
    required this.completedSales,
    required this.voidedSales,
    required this.grossRevenue,
    required this.cashRevenue,
    required this.cardRevenue,
    required this.totalDiscount,
    required this.totalTax,
    required this.topMedicines,
  });

  final ReportPeriod period;
  final List<Sale> scopedSales;
  final List<Sale> completedSales;
  final List<Sale> voidedSales;
  final double grossRevenue;
  final double cashRevenue;
  final double cardRevenue;
  final double totalDiscount;
  final double totalTax;
  final List<TopMedicineStat> topMedicines;

  factory SalesReportMetrics.fromSales(
    List<Sale> sales,
    ReportPeriod period, {
    DateTime? now,
  }) {
    final scoped =
        sales.where((s) => period.includes(s.createdAt, now: now)).toList();
    final completed =
        scoped.where((s) => s.status == SaleStatus.completed).toList();
    final voided = scoped.where((s) => s.status == SaleStatus.voided).toList();

    double grossRevenue = 0;
    double cashRevenue = 0;
    double cardRevenue = 0;
    double totalDiscount = 0;
    double totalTax = 0;

    final medicineTotals =
        <String, ({String name, int qty, double revenue})>{};

    for (final sale in completed) {
      grossRevenue += sale.totalAmount;
      totalDiscount += sale.discountAmount;
      totalTax += sale.taxAmount;
      if (sale.paymentMethod == PaymentMethod.cash) {
        cashRevenue += sale.totalAmount;
      } else if (sale.paymentMethod == PaymentMethod.card) {
        cardRevenue += sale.totalAmount;
      } else {
        final netCash =
            (sale.cashReceived - sale.changeAmount).clamp(0, sale.totalAmount);
        cashRevenue += netCash;
        cardRevenue += (sale.totalAmount - netCash).clamp(0, sale.totalAmount);
      }

      for (final item in sale.items) {
        final key = item.medicineId ?? item.medicineName;
        final prev = medicineTotals[key];
        medicineTotals[key] = (
          name: item.medicineName,
          qty: (prev?.qty ?? 0) + item.quantity,
          revenue: (prev?.revenue ?? 0.0) + item.lineTotal,
        );
      }
    }

    final topMedicines = medicineTotals.values
        .map(
          (entry) => TopMedicineStat(
            name: entry.name,
            quantity: entry.qty,
            revenue: entry.revenue,
          ),
        )
        .toList()
      ..sort((a, b) => b.revenue.compareTo(a.revenue));

    return SalesReportMetrics(
      period: period,
      scopedSales: scoped,
      completedSales: completed,
      voidedSales: voided,
      grossRevenue: grossRevenue,
      cashRevenue: cashRevenue,
      cardRevenue: cardRevenue,
      totalDiscount: totalDiscount,
      totalTax: totalTax,
      topMedicines: topMedicines,
    );
  }
}

/// Computed stock valuation metrics across active medicines.
class InventoryValuationMetrics {
  const InventoryValuationMetrics({
    required this.activeMedicines,
    required this.totalUnits,
    required this.costValue,
    required this.retailValue,
    required this.potentialMargin,
    required this.lowStockCount,
    required this.outOfStockCount,
  });

  final List<Medicine> activeMedicines;
  final int totalUnits;
  final double costValue;
  final double retailValue;
  final double potentialMargin;
  final int lowStockCount;
  final int outOfStockCount;

  factory InventoryValuationMetrics.fromMedicines(List<Medicine> medicines) {
    final active = medicines.where((m) => m.isActive).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    final totalUnits = active.fold<int>(0, (sum, m) => sum + m.stockQuantity);
    final retailValue = active.fold<double>(
      0.0,
      (sum, m) => sum + (m.unitPrice * m.stockQuantity),
    );
    final costValue = active.fold<double>(
      0.0,
      (sum, m) => sum + (m.costPrice * m.stockQuantity),
    );

    return InventoryValuationMetrics(
      activeMedicines: active,
      totalUnits: totalUnits,
      costValue: costValue,
      retailValue: retailValue,
      potentialMargin: retailValue - costValue,
      lowStockCount: active.where((m) => m.isLowStock).length,
      outOfStockCount: active.where((m) => m.isOutOfStock).length,
    );
  }
}
