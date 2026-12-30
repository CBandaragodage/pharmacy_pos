import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/utils/formatters.dart';
import '../../admin/domain/pharmacy_settings.dart';
import '../../pos/domain/sale.dart';
import '../domain/report_data.dart';

/// Builds formatted PDF reports for PharmaCare POS analytics and stock valuation.
abstract final class ReportPdfBuilder {
  static const _brandPrimary = PdfColor.fromInt(0xFF5836EE);
  static const _brandDark = PdfColor.fromInt(0xFF0E0B6E);
  static const _surfaceMuted = PdfColor.fromInt(0xFFF6F9F9);
  static const _borderColor = PdfColor.fromInt(0xFFE2ECEA);
  static const _textDark = PdfColor.fromInt(0xFF1B2B2A);
  static const _textMuted = PdfColor.fromInt(0xFF6B7C7A);
  static const _success = PdfColor.fromInt(0xFF2E9E5B);
  static const _info = PdfColor.fromInt(0xFF0284C7);
  static const _warning = PdfColor.fromInt(0xFFD97706);
  static const _danger = PdfColor.fromInt(0xFFDC2626);

  /// Generates a clean filename for a downloaded PDF report.
  static String buildFilename({
    required ReportPeriod period,
    ReportSection section = ReportSection.full,
    DateTime? now,
  }) {
    final dateStamp = Formatters.date(now ?? DateTime.now());
    if (!section.isPeriodScoped) {
      return 'pharmacare_${section.fileSlug}_$dateStamp.pdf';
    }
    return 'pharmacare_${section.fileSlug}_${period.fileSlug}_$dateStamp.pdf';
  }

  /// Generates PDF bytes for the requested [period] and [section].
  static Future<Uint8List> build({
    required ReportPeriod period,
    required SalesReportMetrics salesMetrics,
    required InventoryValuationMetrics inventoryMetrics,
    required PharmacySettings settings,
    ReportSection section = ReportSection.full,
    String? generatedBy,
    DateTime? generatedAt,
  }) async {
    final timestamp = generatedAt ?? DateTime.now();
    final doc = pw.Document(
      title: '${settings.pharmacyName} - ${section.title}',
      author: generatedBy ?? 'Administrator',
      creator: settings.pharmacyName,
    );

    final sym = settings.currencySymbol;
    final includeSalesSummary = section == ReportSection.full ||
        section == ReportSection.salesSummary;
    final includeTopMedicines = section == ReportSection.full ||
        section == ReportSection.topMedicines;
    final includeTransactions = section == ReportSection.full ||
        section == ReportSection.salesSummary;
    final includeInventory = section == ReportSection.full ||
        section == ReportSection.inventoryValuation;

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(28, 28, 28, 32),
        header: (context) => _buildHeader(
          settings: settings,
          section: section,
          period: period,
          generatedBy: generatedBy,
          generatedAt: timestamp,
        ),
        footer: (context) => _buildFooter(
          context: context,
          settings: settings,
          period: period,
          section: section,
        ),
        build: (context) {
          final widgets = <pw.Widget>[];

          if (includeSalesSummary) {
            widgets.addAll([
              _sectionHeading('Sales & Payment Summary (${period.label})'),
              pw.SizedBox(height: 8),
              _buildKpiGrid(salesMetrics, sym),
              pw.SizedBox(height: 16),
            ]);
          }

          if (includeTopMedicines) {
            widgets.addAll([
              _sectionHeading('Top Selling Medicines (${period.label})'),
              pw.SizedBox(height: 8),
              _buildTopMedicinesSection(salesMetrics, sym),
              pw.SizedBox(height: 16),
            ]);
          }

          if (includeTransactions) {
            widgets.addAll([
              _sectionHeading('Transactions Breakdown (${period.label})'),
              pw.SizedBox(height: 8),
              _buildTransactionsSection(salesMetrics, sym),
              pw.SizedBox(height: 16),
            ]);
          }

          if (includeInventory) {
            widgets.addAll([
              _sectionHeading('Inventory Valuation (Current Active Stock)'),
              pw.SizedBox(height: 8),
              _buildInventorySummary(inventoryMetrics, sym),
              pw.SizedBox(height: 10),
              _buildInventoryTable(inventoryMetrics, sym),
            ]);
          }

          return widgets;
        },
      ),
    );

    return doc.save();
  }

  static pw.Widget _buildHeader({
    required PharmacySettings settings,
    required ReportSection section,
    required ReportPeriod period,
    required String? generatedBy,
    required DateTime generatedAt,
  }) {
    final subtitleParts = <String>[
      if (settings.pharmacyAddress.trim().isNotEmpty)
        settings.pharmacyAddress.trim(),
      if (settings.pharmacyPhone.trim().isNotEmpty)
        settings.pharmacyPhone.trim(),
    ];

    final periodText = section.isPeriodScoped
        ? 'Period: ${period.label} (${_periodRangeLabel(period, generatedAt)})'
        : 'Snapshot: Current Active Stock';

    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 14),
      padding: const pw.EdgeInsets.all(14),
      decoration: pw.BoxDecoration(
        color: _surfaceMuted,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
        border: pw.Border.all(color: _borderColor, width: 0.8),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  settings.pharmacyName,
                  style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                    color: _brandDark,
                  ),
                ),
                if (subtitleParts.isNotEmpty) ...[
                  pw.SizedBox(height: 2),
                  pw.Text(
                    subtitleParts.join(' | '),
                    style: const pw.TextStyle(
                      fontSize: 8.5,
                      color: _textMuted,
                    ),
                  ),
                ],
                pw.SizedBox(height: 6),
                pw.Text(
                  section.title,
                  style: pw.TextStyle(
                    fontSize: 12,
                    fontWeight: pw.FontWeight.bold,
                    color: _brandPrimary,
                  ),
                ),
              ],
            ),
          ),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3,
                ),
                decoration: const pw.BoxDecoration(
                  color: _brandPrimary,
                  borderRadius: pw.BorderRadius.all(pw.Radius.circular(4)),
                ),
                child: pw.Text(
                  section.isPeriodScoped ? period.label : 'Inventory',
                  style: pw.TextStyle(
                    fontSize: 8.5,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                  ),
                ),
              ),
              pw.SizedBox(height: 5),
              pw.Text(
                periodText,
                style: const pw.TextStyle(fontSize: 8.5, color: _textDark),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                'Generated: ${Formatters.dateTime(generatedAt)}',
                style: const pw.TextStyle(fontSize: 8, color: _textMuted),
              ),
              if (generatedBy != null && generatedBy.trim().isNotEmpty)
                pw.Text(
                  'By: ${generatedBy.trim()}',
                  style: const pw.TextStyle(fontSize: 8, color: _textMuted),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildFooter({
    required pw.Context context,
    required PharmacySettings settings,
    required ReportPeriod period,
    required ReportSection section,
  }) {
    final scopeLabel = section.isPeriodScoped ? period.label : 'Inventory';
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 10),
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: const pw.BoxDecoration(
        border: pw.Border(
          top: pw.BorderSide(color: _borderColor, width: 0.6),
        ),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            '${settings.pharmacyName} - ${section.title} ($scopeLabel)',
            style: const pw.TextStyle(fontSize: 8, color: _textMuted),
          ),
          pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 8, color: _textMuted),
          ),
        ],
      ),
    );
  }

  static pw.Widget _sectionHeading(String text) {
    return pw.Text(
      text,
      style: pw.TextStyle(
        fontSize: 11.5,
        fontWeight: pw.FontWeight.bold,
        color: _textDark,
      ),
    );
  }

  static pw.Widget _buildKpiGrid(SalesReportMetrics metrics, String sym) {
    return pw.Row(
      children: [
        pw.Expanded(
          child: _kpiCard(
            label: 'Net Sales Revenue',
            value: Formatters.currency(metrics.grossRevenue, symbol: sym),
            detail:
                '${metrics.completedSales.length} completed | ${metrics.voidedSales.length} voided',
            accent: _brandPrimary,
          ),
        ),
        pw.SizedBox(width: 8),
        pw.Expanded(
          child: _kpiCard(
            label: 'Cash Collected',
            value: Formatters.currency(metrics.cashRevenue, symbol: sym),
            detail: 'Counter cash payments',
            accent: _success,
          ),
        ),
        pw.SizedBox(width: 8),
        pw.Expanded(
          child: _kpiCard(
            label: 'Card Collected',
            value: Formatters.currency(metrics.cardRevenue, symbol: sym),
            detail: 'POS card terminals',
            accent: _info,
          ),
        ),
        pw.SizedBox(width: 8),
        pw.Expanded(
          child: _kpiCard(
            label: 'Discounts / Tax',
            value: Formatters.currency(metrics.totalDiscount, symbol: sym),
            detail: 'Tax: ${Formatters.currency(metrics.totalTax, symbol: sym)}',
            accent: _warning,
          ),
        ),
      ],
    );
  }

  static pw.Widget _kpiCard({
    required String label,
    required String value,
    required String detail,
    required PdfColor accent,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(5)),
        border: pw.Border.all(color: _borderColor, width: 0.8),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: 8,
              fontWeight: pw.FontWeight.bold,
              color: _textMuted,
            ),
          ),
          pw.SizedBox(height: 5),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: 12,
              fontWeight: pw.FontWeight.bold,
              color: accent,
            ),
          ),
          pw.SizedBox(height: 3),
          pw.Text(
            detail,
            style: const pw.TextStyle(fontSize: 7.5, color: _textMuted),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildTopMedicinesSection(
    SalesReportMetrics metrics,
    String sym,
  ) {
    if (metrics.topMedicines.isEmpty) {
      return _emptyNotice('No completed sales in selected period.');
    }

    final rows = <List<String>>[
      for (var i = 0; i < metrics.topMedicines.length; i++)
        [
          '${i + 1}',
          metrics.topMedicines[i].name,
          '${metrics.topMedicines[i].quantity} unit(s)',
          Formatters.currency(metrics.topMedicines[i].revenue, symbol: sym),
        ],
    ];

    return pw.TableHelper.fromTextArray(
      headers: const ['#', 'Medicine', 'Units Dispensed', 'Revenue'],
      data: rows,
      border: pw.TableBorder.all(color: _borderColor, width: 0.6),
      headerStyle: pw.TextStyle(
        fontSize: 8.5,
        fontWeight: pw.FontWeight.bold,
        color: PdfColors.white,
      ),
      headerDecoration: const pw.BoxDecoration(color: _brandDark),
      cellStyle: const pw.TextStyle(fontSize: 8.5, color: _textDark),
      oddRowDecoration: const pw.BoxDecoration(color: _surfaceMuted),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 5),
      columnWidths: {
        0: const pw.FixedColumnWidth(28),
        1: const pw.FlexColumnWidth(3),
        2: const pw.FlexColumnWidth(1.4),
        3: const pw.FlexColumnWidth(1.4),
      },
      cellAlignments: {
        0: pw.Alignment.center,
        1: pw.Alignment.centerLeft,
        2: pw.Alignment.centerRight,
        3: pw.Alignment.centerRight,
      },
    );
  }

  static pw.Widget _buildTransactionsSection(
    SalesReportMetrics metrics,
    String sym,
  ) {
    if (metrics.scopedSales.isEmpty) {
      return _emptyNotice('No transactions recorded in selected period.');
    }

    final sorted = List<Sale>.from(metrics.scopedSales)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final rows = sorted.map((sale) {
      final cashier =
          sale.cashierName.trim().isEmpty ? '-' : sale.cashierName.trim();
      return [
        sale.receiptNumber.isEmpty ? sale.id : sale.receiptNumber,
        Formatters.dateTime(sale.createdAt),
        cashier,
        sale.paymentMethod.label,
        sale.status.label,
        Formatters.currency(sale.totalAmount, symbol: sym),
      ];
    }).toList();

    return pw.TableHelper.fromTextArray(
      headers: const [
        'Receipt #',
        'Date & Time',
        'Cashier',
        'Payment',
        'Status',
        'Total',
      ],
      data: rows,
      border: pw.TableBorder.all(color: _borderColor, width: 0.6),
      headerStyle: pw.TextStyle(
        fontSize: 8,
        fontWeight: pw.FontWeight.bold,
        color: PdfColors.white,
      ),
      headerDecoration: const pw.BoxDecoration(color: _brandPrimary),
      cellStyle: const pw.TextStyle(fontSize: 7.8, color: _textDark),
      oddRowDecoration: const pw.BoxDecoration(color: _surfaceMuted),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      columnWidths: {
        0: const pw.FlexColumnWidth(1.4),
        1: const pw.FlexColumnWidth(1.6),
        2: const pw.FlexColumnWidth(1.4),
        3: const pw.FlexColumnWidth(1.1),
        4: const pw.FlexColumnWidth(0.9),
        5: const pw.FlexColumnWidth(1.2),
      },
      cellAlignments: {
        0: pw.Alignment.centerLeft,
        1: pw.Alignment.centerLeft,
        2: pw.Alignment.centerLeft,
        3: pw.Alignment.centerLeft,
        4: pw.Alignment.center,
        5: pw.Alignment.centerRight,
      },
    );
  }

  static pw.Widget _buildInventorySummary(
    InventoryValuationMetrics metrics,
    String sym,
  ) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: _surfaceMuted,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(5)),
        border: pw.Border.all(color: _borderColor, width: 0.8),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          _valuationMetric('Total Units in Stock', '${metrics.totalUnits} units'),
          _valuationMetric(
            'Total Cost Value',
            Formatters.currency(metrics.costValue, symbol: sym),
          ),
          _valuationMetric(
            'Total Retail Value',
            Formatters.currency(metrics.retailValue, symbol: sym),
          ),
          _valuationMetric(
            'Estimated Margin',
            Formatters.currency(metrics.potentialMargin, symbol: sym),
            valueColor: metrics.potentialMargin >= 0 ? _success : _danger,
          ),
        ],
      ),
    );
  }

  static pw.Widget _valuationMetric(
    String label,
    String value, {
    PdfColor valueColor = _textDark,
  }) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          label,
          style: const pw.TextStyle(fontSize: 7.5, color: _textMuted),
        ),
        pw.SizedBox(height: 3),
        pw.Text(
          value,
          style: pw.TextStyle(
            fontSize: 10,
            fontWeight: pw.FontWeight.bold,
            color: valueColor,
          ),
        ),
      ],
    );
  }

  static pw.Widget _buildInventoryTable(
    InventoryValuationMetrics metrics,
    String sym,
  ) {
    if (metrics.activeMedicines.isEmpty) {
      return _emptyNotice('No active medicines in inventory.');
    }

    final rows = metrics.activeMedicines.map((med) {
      final retailVal = med.unitPrice * med.stockQuantity;
      return [
        med.name,
        med.category,
        med.batchNumber.isEmpty ? '-' : med.batchNumber,
        '${med.stockQuantity}',
        Formatters.currency(med.costPrice, symbol: sym),
        Formatters.currency(med.unitPrice, symbol: sym),
        Formatters.currency(retailVal, symbol: sym),
      ];
    }).toList();

    return pw.TableHelper.fromTextArray(
      headers: const [
        'Medicine',
        'Category',
        'Batch',
        'Stock',
        'Cost',
        'Price',
        'Retail Value',
      ],
      data: rows,
      border: pw.TableBorder.all(color: _borderColor, width: 0.6),
      headerStyle: pw.TextStyle(
        fontSize: 8,
        fontWeight: pw.FontWeight.bold,
        color: PdfColors.white,
      ),
      headerDecoration: const pw.BoxDecoration(color: _brandDark),
      cellStyle: const pw.TextStyle(fontSize: 7.8, color: _textDark),
      oddRowDecoration: const pw.BoxDecoration(color: _surfaceMuted),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
      columnWidths: {
        0: const pw.FlexColumnWidth(2.4),
        1: const pw.FlexColumnWidth(1.3),
        2: const pw.FlexColumnWidth(0.9),
        3: const pw.FlexColumnWidth(0.7),
        4: const pw.FlexColumnWidth(1.0),
        5: const pw.FlexColumnWidth(1.0),
        6: const pw.FlexColumnWidth(1.2),
      },
      cellAlignments: {
        0: pw.Alignment.centerLeft,
        1: pw.Alignment.centerLeft,
        2: pw.Alignment.centerLeft,
        3: pw.Alignment.centerRight,
        4: pw.Alignment.centerRight,
        5: pw.Alignment.centerRight,
        6: pw.Alignment.centerRight,
      },
    );
  }

  static pw.Widget _emptyNotice(String message) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(14),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(5)),
        border: pw.Border.all(color: _borderColor, width: 0.8),
      ),
      child: pw.Center(
        child: pw.Text(
          message,
          style: const pw.TextStyle(fontSize: 9, color: _textMuted),
        ),
      ),
    );
  }

  static String _periodRangeLabel(ReportPeriod period, DateTime now) {
    final today = Formatters.date(now);
    return switch (period) {
      ReportPeriod.today => today,
      ReportPeriod.week =>
        '${Formatters.date(now.subtract(const Duration(days: 7)))} to $today',
      ReportPeriod.month =>
        '${Formatters.date(now.subtract(const Duration(days: 30)))} to $today',
      ReportPeriod.all => 'All recorded dates',
    };
  }
}
