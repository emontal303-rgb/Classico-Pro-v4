import 'dart:typed_data';

/// Paper width targets supported by the unified thermal print pipeline.
enum ThermalPaperSize {
  mm58(widthMm: 58, dotsWidth: 384),
  mm80(widthMm: 80, dotsWidth: 576);

  const ThermalPaperSize({
    required this.widthMm,
    required this.dotsWidth,
  });

  final double widthMm;
  final int dotsWidth;
}

/// Single billable line rendered on receipts and kitchen bons.
class ReceiptLineItem {
  const ReceiptLineItem({
    required this.name,
    required this.qty,
    required this.unitPricePiasters,
    required this.totalPiasters,
    this.notes,
  });

  final String name;
  final int qty;
  final int unitPricePiasters;
  final int totalPiasters;
  final String? notes;
}

/// Receipt payload for gaming room sessions, lounge invoices, or quick POS.
class ReceiptDocument {
  const ReceiptDocument({
    required this.businessName,
    required this.title,
    required this.referenceCode,
    required this.issuedAtLocal,
    required this.cashierName,
    required this.lines,
    required this.subtotalPiasters,
    required this.totalPiasters,
    required this.paymentMethodLabel,
    this.timeDetailLabel,
    this.timeCostPiasters = 0,
    this.customerName,
    this.footerNote = 'شكراً لزيارتكم',
    this.logoBytes,
  });

  final String businessName;
  final String title;
  final String referenceCode;
  final DateTime issuedAtLocal;
  final String cashierName;
  final String? timeDetailLabel;
  final int timeCostPiasters;
  final List<ReceiptLineItem> lines;
  final int subtotalPiasters;
  final int totalPiasters;
  final String paymentMethodLabel;
  final String? customerName;
  final String footerNote;
  final Uint8List? logoBytes;
}

/// Kitchen / Bar preparation ticket omitting prices unless requested.
class KitchenBonDocument {
  const KitchenBonDocument({
    required this.businessName,
    required this.sourceLabel,
    required this.issuedAtLocal,
    required this.cashierName,
    required this.lines,
    this.notes,
  });

  final String businessName;
  final String sourceLabel;
  final DateTime issuedAtLocal;
  final String cashierName;
  final List<ReceiptLineItem> lines;
  final String? notes;
}

/// Single entry inside a customer statement PDF.
class CustomerStatementLine {
  const CustomerStatementLine({
    required this.dateLabel,
    required this.description,
    required this.entryTypeLabel,
    required this.amountPiasters,
    required this.runningBalancePiasters,
    required this.processedByName,
  });

  final String dateLabel;
  final String description;
  final String entryTypeLabel;
  final int amountPiasters;
  final int runningBalancePiasters;
  final String processedByName;
}

/// Full B&W A4 PDF statement for a unified credit customer account.
class CustomerStatementDocument {
  const CustomerStatementDocument({
    required this.businessName,
    required this.customerName,
    required this.generatedAtLocal,
    required this.currentBalancePiasters,
    required this.creditLimitPiasters,
    required this.lines,
    this.customerPhone,
  });

  final String businessName;
  final String customerName;
  final String? customerPhone;
  final DateTime generatedAtLocal;
  final int currentBalancePiasters;
  final int creditLimitPiasters;
  final List<CustomerStatementLine> lines;
}
