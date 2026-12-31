import 'dart:typed_data';

import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/printing/print_models.dart';
import 'package:classico_pro/core/printing/statement_pdf_builder.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Pure monochrome B&W PDF builder (`PdfColors.black` on `PdfColors.white`)
/// with Arabic RTL layout and aligned tabular spacing for thermal rolls and A4.
abstract final class BwPdfBuilder {
  static String formatTimestamp(DateTime dt) {
    final String y = dt.year.toString().padLeft(4, '0');
    final String m = dt.month.toString().padLeft(2, '0');
    final String d = dt.day.toString().padLeft(2, '0');
    final String hh = dt.hour.toString().padLeft(2, '0');
    final String mm = dt.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  static Future<Uint8List> buildCustomerStatementPdf({
    required CustomerStatementDocument doc,
    required pw.Font regularFont,
    required pw.Font boldFont,
  }) => buildCustomerStatementPdfImpl(
    doc: doc,
    regularFont: regularFont,
    boldFont: boldFont,
    formatTimestamp: formatTimestamp,
  );

  static Future<Uint8List> buildReceiptPdf({
    required ReceiptDocument doc,
    required ThermalPaperSize paperSize,
    required pw.Font regularFont,
    required pw.Font boldFont,
  }) async {
    final double widthPt = paperSize.widthMm * PdfPageFormat.mm;
    final double estHeightMm = 95 + (doc.lines.length * 8.5);
    final PdfPageFormat format = PdfPageFormat(
      widthPt,
      estHeightMm * PdfPageFormat.mm,
      marginAll: 3 * PdfPageFormat.mm,
    );
    final pw.Document pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: regularFont, bold: boldFont),
    );
    final double bodySize = paperSize == ThermalPaperSize.mm58 ? 8.0 : 9.0;

    pdf.addPage(
      pw.Page(
        pageFormat: format,
        build: (pw.Context _) => pw.Directionality(
          textDirection: pw.TextDirection.rtl,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: <pw.Widget>[
              if (doc.logoBytes != null && doc.logoBytes!.isNotEmpty) ...<pw.Widget>[
                pw.Center(
                  child: pw.Image(
                    pw.MemoryImage(doc.logoBytes!),
                    width: paperSize == ThermalPaperSize.mm58 ? 34 : 42,
                    height: paperSize == ThermalPaperSize.mm58 ? 34 : 42,
                    fit: pw.BoxFit.contain,
                  ),
                ),
                pw.SizedBox(height: 4),
              ],
              pw.Center(
                child: pw.Text(
                  doc.businessName,
                  style: pw.TextStyle(font: boldFont, fontSize: bodySize + 4),
                  textAlign: pw.TextAlign.center,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Center(
                child: pw.Text(
                  doc.title,
                  style: pw.TextStyle(font: boldFont, fontSize: bodySize + 1),
                  textAlign: pw.TextAlign.center,
                ),
              ),
              pw.SizedBox(height: 4),
              _dashedRule(),
              _metaRow('رقم المرجع:', doc.referenceCode, bodySize),
              _metaRow('التاريخ:', formatTimestamp(doc.issuedAtLocal), bodySize),
              _metaRow('الكاشير:', doc.cashierName, bodySize),
              if (doc.customerName != null && doc.customerName!.isNotEmpty)
                _metaRow('العميل:', doc.customerName!, bodySize),
              _dashedRule(),
              if (doc.timeDetailLabel != null) ...<pw.Widget>[
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: <pw.Widget>[
                    pw.Expanded(
                      child: pw.Text(
                        doc.timeDetailLabel!,
                        style: pw.TextStyle(font: boldFont, fontSize: bodySize),
                      ),
                    ),
                    pw.Directionality(
                      textDirection: pw.TextDirection.ltr,
                      child: pw.Text(
                        Money.fromPiasters(doc.timeCostPiasters).formatEgp(),
                        style: pw.TextStyle(font: boldFont, fontSize: bodySize),
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 3),
                _dashedRule(),
              ],
              if (doc.lines.isNotEmpty) ...<pw.Widget>[
                _receiptHeaderRow(boldFont, bodySize),
                pw.Container(height: 0.7, color: PdfColors.black),
                pw.SizedBox(height: 2),
                for (final ReceiptLineItem line in doc.lines)
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
                    child: pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: <pw.Widget>[
                        pw.Expanded(
                          flex: 5,
                          child: pw.Text(
                            line.name,
                            style: pw.TextStyle(fontSize: bodySize),
                          ),
                        ),
                        pw.SizedBox(
                          width: 24,
                          child: pw.Text(
                            '${line.qty}',
                            textAlign: pw.TextAlign.center,
                            style: pw.TextStyle(fontSize: bodySize),
                          ),
                        ),
                        pw.SizedBox(
                          width: 48,
                          child: pw.Directionality(
                            textDirection: pw.TextDirection.ltr,
                            child: pw.Text(
                              Money.fromPiasters(
                                line.totalPiasters,
                              ).formatEgp(withCurrency: false),
                              textAlign: pw.TextAlign.right,
                              style: pw.TextStyle(fontSize: bodySize),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                _dashedRule(),
              ],
              _metaRow(
                'الإجمالي الفرعي:',
                Money.fromPiasters(doc.subtotalPiasters).formatEgp(),
                bodySize,
                ltrValue: true,
              ),
              pw.SizedBox(height: 2),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 4),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.black, width: 1),
                ),
                child: _metaRow(
                  'الإجمالي النهائي:',
                  Money.fromPiasters(doc.totalPiasters).formatEgp(),
                  bodySize + 1.5,
                  bold: true,
                  boldFont: boldFont,
                  ltrValue: true,
                ),
              ),
              pw.SizedBox(height: 3),
              _metaRow('طريقة الدفع:', doc.paymentMethodLabel, bodySize),
              pw.SizedBox(height: 6),
              pw.Center(
                child: pw.Text(
                  doc.footerNote,
                  style: pw.TextStyle(font: boldFont, fontSize: bodySize),
                  textAlign: pw.TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return pdf.save();
  }

  static Future<Uint8List> buildKitchenBonPdf({
    required KitchenBonDocument doc,
    required ThermalPaperSize paperSize,
    required pw.Font regularFont,
    required pw.Font boldFont,
  }) async {
    final double widthPt = paperSize.widthMm * PdfPageFormat.mm;
    final double estHeightMm = 68 + (doc.lines.length * 10);
    final PdfPageFormat format = PdfPageFormat(
      widthPt,
      estHeightMm * PdfPageFormat.mm,
      marginAll: 3 * PdfPageFormat.mm,
    );
    final pw.Document pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: regularFont, bold: boldFont),
    );
    final double bodySize = paperSize == ThermalPaperSize.mm58 ? 9.5 : 10.5;

    pdf.addPage(
      pw.Page(
        pageFormat: format,
        build: (pw.Context _) => pw.Directionality(
          textDirection: pw.TextDirection.rtl,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: <pw.Widget>[
              pw.Center(
                child: pw.Text(
                  'بون تحضير مطبخ / بار',
                  style: pw.TextStyle(font: boldFont, fontSize: bodySize + 3),
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Center(
                child: pw.Text(
                  doc.businessName,
                  style: pw.TextStyle(fontSize: bodySize - 1),
                ),
              ),
              _dashedRule(),
              _metaRow('المكان:', doc.sourceLabel, bodySize, bold: true, boldFont: boldFont),
              _metaRow('الوقت:', formatTimestamp(doc.issuedAtLocal), bodySize - 1),
              _metaRow('الموظف:', doc.cashierName, bodySize - 1),
              _dashedRule(),
              for (final ReceiptLineItem line in doc.lines)
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: <pw.Widget>[
                      pw.Container(
                        width: 28,
                        padding: const pw.EdgeInsets.symmetric(vertical: 1),
                        decoration: pw.BoxDecoration(
                          border: pw.Border.all(color: PdfColors.black, width: 0.9),
                        ),
                        child: pw.Text(
                          '${line.qty}×',
                          textAlign: pw.TextAlign.center,
                          style: pw.TextStyle(font: boldFont, fontSize: bodySize),
                        ),
                      ),
                      pw.SizedBox(width: 6),
                      pw.Expanded(
                        child: pw.Text(
                          line.name,
                          style: pw.TextStyle(font: boldFont, fontSize: bodySize),
                        ),
                      ),
                    ],
                  ),
                ),
              if (doc.notes != null && doc.notes!.isNotEmpty) ...<pw.Widget>[
                _dashedRule(),
                pw.Text(
                  'ملاحظات: ${doc.notes}',
                  style: pw.TextStyle(font: boldFont, fontSize: bodySize - 1),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return pdf.save();
  }

  static pw.Widget _dashedRule() => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 3),
    child: pw.Divider(
      color: PdfColors.black,
      thickness: 0.6,
      height: 1,
      borderStyle: pw.BorderStyle.dashed,
    ),
  );

  static pw.Widget _receiptHeaderRow(pw.Font boldFont, double size) => pw.Row(
    children: <pw.Widget>[
      pw.Expanded(
        flex: 5,
        child: pw.Text('الصنف', style: pw.TextStyle(font: boldFont, fontSize: size)),
      ),
      pw.SizedBox(
        width: 24,
        child: pw.Text(
          'كمية',
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(font: boldFont, fontSize: size),
        ),
      ),
      pw.SizedBox(
        width: 48,
        child: pw.Text(
          'المبلغ',
          textAlign: pw.TextAlign.left,
          style: pw.TextStyle(font: boldFont, fontSize: size),
        ),
      ),
    ],
  );

  static pw.Widget _metaRow(
    String label,
    String value,
    double size, {
    bool bold = false,
    pw.Font? boldFont,
    bool ltrValue = false,
  }) {
    final pw.TextStyle style = pw.TextStyle(
      font: bold ? boldFont : null,
      fontSize: size,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    );
    final pw.Widget valueWidget = pw.Text(value, style: style);
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: <pw.Widget>[
          pw.Text(label, style: style),
          if (ltrValue)
            pw.Directionality(textDirection: pw.TextDirection.ltr, child: valueWidget)
          else
            pw.Flexible(
              child: pw.Align(alignment: pw.Alignment.centerLeft, child: valueWidget),
            ),
        ],
      ),
    );
  }
}
