import 'dart:io';
import 'dart:typed_data';

import 'package:classico_pro/core/icons/brand_assets.dart';
import 'package:classico_pro/core/printing/bw_pdf_builder.dart';
import 'package:classico_pro/core/printing/pdf_font_loader.dart';
import 'package:classico_pro/core/printing/print_models.dart';
import 'package:classico_pro/core/printing/report_excel_builder.dart';
import 'package:classico_pro/core/printing/report_pdf_builder.dart';
import 'package:classico_pro/core/printing/thermal_rasterizer.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// Unified print & PDF service for Classico Pro v4:
/// - Crisp B&W Arabic thermal receipts (`58mm` / `80mm`)
/// - Kitchen / Bar preparation bons
/// - Crisp B&W A4 PDF customer statements (fixing legacy fake toast!)
/// - Monochrome raster ESC/POS command stream generation
class DocumentPrintService {
  DocumentPrintService({PdfFontLoader? fontLoader})
    : _fontLoader = fontLoader ?? PdfFontLoader();

  final PdfFontLoader _fontLoader;

  Future<Uint8List> buildReceiptPdf(
    ReceiptDocument doc, {
    ThermalPaperSize paperSize = ThermalPaperSize.mm80,
    pw.Font? regularFontOverride,
    pw.Font? boldFontOverride,
  }) async {
    final ({pw.Font regular, pw.Font bold}) fonts =
        (regularFontOverride != null && boldFontOverride != null)
        ? (regular: regularFontOverride, bold: boldFontOverride)
        : await _fontLoader.load();
    return BwPdfBuilder.buildReceiptPdf(
      doc: doc,
      paperSize: paperSize,
      regularFont: fonts.regular,
      boldFont: fonts.bold,
    );
  }

  Future<Uint8List> buildKitchenBonPdf(
    KitchenBonDocument doc, {
    ThermalPaperSize paperSize = ThermalPaperSize.mm80,
    pw.Font? regularFontOverride,
    pw.Font? boldFontOverride,
  }) async {
    final ({pw.Font regular, pw.Font bold}) fonts =
        (regularFontOverride != null && boldFontOverride != null)
        ? (regular: regularFontOverride, bold: boldFontOverride)
        : await _fontLoader.load();
    return BwPdfBuilder.buildKitchenBonPdf(
      doc: doc,
      paperSize: paperSize,
      regularFont: fonts.regular,
      boldFont: fonts.bold,
    );
  }

  Future<Uint8List> buildCustomerStatementPdf(
    CustomerStatementDocument doc, {
    pw.Font? regularFontOverride,
    pw.Font? boldFontOverride,
  }) async {
    final ({pw.Font regular, pw.Font bold}) fonts =
        (regularFontOverride != null && boldFontOverride != null)
        ? (regular: regularFontOverride, bold: boldFontOverride)
        : await _fontLoader.load();
    return BwPdfBuilder.buildCustomerStatementPdf(
      doc: doc,
      regularFont: fonts.regular,
      boldFont: fonts.bold,
    );
  }

  Future<Uint8List> buildEscPosReceiptBytes(
    ReceiptDocument doc, {
    ThermalPaperSize paperSize = ThermalPaperSize.mm80,
    bool cut = true,
  }) async {
    final Uint8List pdfBytes = await buildReceiptPdf(doc, paperSize: paperSize);
    return ThermalRasterizer.pdfToEscPosBytes(
      pdfBytes: pdfBytes,
      paperSize: paperSize,
      cut: cut,
    );
  }

  /// Resolves the active brand logo bytes: custom PNG file if present,
  /// otherwise the bundled default app icon (`BrandAssets.appIconPath`).
  static Future<Uint8List?> resolveLogoBytes({String? customLogoPath}) async {
    if (customLogoPath != null && customLogoPath.trim().isNotEmpty) {
      final File file = File(customLogoPath.trim());
      if (file.existsSync()) {
        try {
          return await file.readAsBytes();
        } on Object {
          // Fall through to bundled default icon.
        }
      }
    }
    try {
      final ByteData data = await rootBundle.load(BrandAssets.appIconPath);
      return data.buffer.asUint8List();
    } on Object {
      return null;
    }
  }

  Future<bool> printReceipt(
    ReceiptDocument doc, {
    ThermalPaperSize paperSize = ThermalPaperSize.mm80,
    String? customLogoPath,
  }) async {
    final Uint8List? effectiveLogo =
        doc.logoBytes ?? await resolveLogoBytes(customLogoPath: customLogoPath);
    final ReceiptDocument withLogo = effectiveLogo == doc.logoBytes
        ? doc
        : ReceiptDocument(
            businessName: doc.businessName,
            title: doc.title,
            referenceCode: doc.referenceCode,
            issuedAtLocal: doc.issuedAtLocal,
            cashierName: doc.cashierName,
            timeDetailLabel: doc.timeDetailLabel,
            timeCostPiasters: doc.timeCostPiasters,
            lines: doc.lines,
            subtotalPiasters: doc.subtotalPiasters,
            totalPiasters: doc.totalPiasters,
            paymentMethodLabel: doc.paymentMethodLabel,
            customerName: doc.customerName,
            footerNote: doc.footerNote,
            logoBytes: effectiveLogo,
          );
    final Uint8List bytes = await buildReceiptPdf(withLogo, paperSize: paperSize);
    return Printing.layoutPdf(
      name: 'receipt_${doc.referenceCode}.pdf',
      format: PdfPageFormat(
        paperSize.widthMm * PdfPageFormat.mm,
        200 * PdfPageFormat.mm,
      ),
      onLayout: (PdfPageFormat _) async => bytes,
    );
  }

  Future<bool> printKitchenBon(
    KitchenBonDocument doc, {
    ThermalPaperSize paperSize = ThermalPaperSize.mm80,
  }) async {
    final Uint8List bytes = await buildKitchenBonPdf(doc, paperSize: paperSize);
    return Printing.layoutPdf(
      name: 'kitchen_bon.pdf',
      format: PdfPageFormat(
        paperSize.widthMm * PdfPageFormat.mm,
        150 * PdfPageFormat.mm,
      ),
      onLayout: (PdfPageFormat _) async => bytes,
    );
  }

  Future<bool> printCustomerStatement(CustomerStatementDocument doc) async {
    final Uint8List bytes = await buildCustomerStatementPdf(doc);
    return Printing.layoutPdf(
      name: 'statement_${doc.customerName}.pdf',
      format: PdfPageFormat.a4,
      onLayout: (PdfPageFormat _) async => bytes,
    );
  }

  Future<void> sharePdf(Uint8List pdfBytes, String filename) async {
    await Printing.sharePdf(bytes: pdfBytes, filename: filename);
  }

  Future<Uint8List> buildReportPdf(
    ReportPdfDocument doc, {
    pw.Font? regularFontOverride,
    pw.Font? boldFontOverride,
  }) async {
    final ({pw.Font regular, pw.Font bold}) fonts =
        (regularFontOverride != null && boldFontOverride != null)
        ? (regular: regularFontOverride, bold: boldFontOverride)
        : await _fontLoader.load();
    return ReportPdfBuilder.buildReportPdf(
      doc: doc,
      regularFont: fonts.regular,
      boldFont: fonts.bold,
    );
  }

  Future<bool> printReportPdf(ReportPdfDocument doc, String filename) async {
    final Uint8List bytes = await buildReportPdf(doc);
    return Printing.layoutPdf(
      name: filename,
      format: PdfPageFormat.a4,
      onLayout: (PdfPageFormat _) async => bytes,
    );
  }

  Future<Uint8List> buildReportExcel(ExcelTablePayload payload) =>
      ReportExcelBuilder.buildWorkbookBytes(payload);
}

final Provider<DocumentPrintService> documentPrintServiceProvider =
    Provider<DocumentPrintService>((Ref ref) => DocumentPrintService());
