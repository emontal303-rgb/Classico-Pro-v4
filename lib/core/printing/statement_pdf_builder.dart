import 'dart:typed_data';

import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/printing/print_models.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Crisp B&W A4 PDF customer statement builder (`PdfColors.black` on white,
/// repeating header, Arabic RTL shaping, tabular numeric alignment).
Future<Uint8List> buildCustomerStatementPdfImpl({
  required CustomerStatementDocument doc,
  required pw.Font regularFont,
  required pw.Font boldFont,
  required String Function(DateTime) formatTimestamp,
}) async {
  final pw.Document pdf = pw.Document(
    theme: pw.ThemeData.withFont(base: regularFont, bold: boldFont),
  );

  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(24),
      header: (pw.Context _) => pw.Directionality(
        textDirection: pw.TextDirection.rtl,
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: <pw.Widget>[
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: <pw.Widget>[
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: <pw.Widget>[
                    pw.Text(
                      doc.businessName,
                      style: pw.TextStyle(font: boldFont, fontSize: 16),
                    ),
                    pw.Text(
                      'كشف حساب عميل',
                      style: pw.TextStyle(font: boldFont, fontSize: 12),
                    ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: <pw.Widget>[
                    pw.Text(
                      'تاريخ الطباعة: ${formatTimestamp(doc.generatedAtLocal)}',
                      style: const pw.TextStyle(fontSize: 9),
                    ),
                    pw.Text(
                      'العميل: ${doc.customerName}',
                      style: pw.TextStyle(font: boldFont, fontSize: 10),
                    ),
                    if (doc.customerPhone != null && doc.customerPhone!.isNotEmpty)
                      pw.Directionality(
                        textDirection: pw.TextDirection.ltr,
                        child: pw.Text(
                          doc.customerPhone!,
                          style: const pw.TextStyle(fontSize: 9),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 8),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.black, width: 0.9),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: <pw.Widget>[
                  pw.Text(
                    'الرصيد المستحق الحالي: ${Money.fromPiasters(doc.currentBalancePiasters).formatEgp()}',
                    style: pw.TextStyle(font: boldFont, fontSize: 10.5),
                  ),
                  pw.Text(
                    doc.creditLimitPiasters > 0
                        ? 'الحد الائتماني: ${Money.fromPiasters(doc.creditLimitPiasters).formatEgp()}'
                        : 'الحد الائتماني: مفتوح',
                    style: const pw.TextStyle(fontSize: 9.5),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 10),
          ],
        ),
      ),
      build: (pw.Context _) => <pw.Widget>[
        pw.Directionality(
          textDirection: pw.TextDirection.rtl,
          child: doc.lines.isEmpty
              ? pw.Container(
                  padding: const pw.EdgeInsets.all(16),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.black, width: 0.6),
                  ),
                  child: pw.Center(
                    child: pw.Text('لا توجد حركات مسجلة لهذا العميل.'),
                  ),
                )
              : pw.TableHelper.fromTextArray(
                  border: pw.TableBorder.all(color: PdfColors.black, width: 0.5),
                  headerStyle: pw.TextStyle(
                    font: boldFont,
                    fontSize: 9,
                    color: PdfColors.black,
                  ),
                  cellStyle: const pw.TextStyle(
                    fontSize: 8.5,
                    color: PdfColors.black,
                  ),
                  headerDecoration: const pw.BoxDecoration(color: PdfColors.white),
                  cellAlignment: pw.Alignment.centerRight,
                  headerAlignment: pw.Alignment.centerRight,
                  columnWidths: const <int, pw.TableColumnWidth>{
                    0: pw.FlexColumnWidth(1.5),
                    1: pw.FlexColumnWidth(1.4),
                    2: pw.FlexColumnWidth(1.4),
                    3: pw.FlexColumnWidth(3.0),
                    4: pw.FlexColumnWidth(1.4),
                    5: pw.FlexColumnWidth(1.8),
                  },
                  headers: const <String>[
                    'الرصيد التراكمي',
                    'المبلغ',
                    'النوع',
                    'البيان',
                    'الموظف',
                    'التاريخ',
                  ],
                  data: doc.lines
                      .map(
                        (CustomerStatementLine l) => <String>[
                          Money.fromPiasters(
                            l.runningBalancePiasters,
                          ).formatEgp(withCurrency: false),
                          '${l.amountPiasters > 0 ? '+' : ''}${Money.fromPiasters(l.amountPiasters).formatEgp(withCurrency: false)}',
                          l.entryTypeLabel,
                          l.description,
                          l.processedByName,
                          l.dateLabel,
                        ],
                      )
                      .toList(growable: false),
                ),
        ),
      ],
      footer: (pw.Context ctx) => pw.Directionality(
        textDirection: pw.TextDirection.rtl,
        child: pw.Container(
          alignment: pw.Alignment.centerLeft,
          padding: const pw.EdgeInsets.only(top: 6),
          child: pw.Text(
            'صفحة ${ctx.pageNumber} من ${ctx.pagesCount}',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.black),
          ),
        ),
      ),
    ),
  );
  return pdf.save();
}
