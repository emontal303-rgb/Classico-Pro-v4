import 'dart:typed_data';

import 'package:classico_pro/core/accounting/money.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Row model for crisp B&W printable financial/Z-report/archive A4 tables.
class ReportPdfTableRow {
  const ReportPdfTableRow({required this.cells, this.isBold = false});

  final List<String> cells;
  final bool isBold;
}

class ReportPdfDocument {
  const ReportPdfDocument({
    required this.businessName,
    required this.title,
    required this.subtitle,
    required this.issuedAtLocal,
    required this.kpiPairs,
    required this.headers,
    required this.columnFlex,
    required this.rows,
    this.footerNote,
  });

  final String businessName;
  final String title;
  final String subtitle;
  final DateTime issuedAtLocal;
  final List<({String label, String value})> kpiPairs;
  final List<String> headers;
  final List<int> columnFlex;
  final List<ReportPdfTableRow> rows;
  final String? footerNote;
}

/// Pure monochrome B&W A4 report PDF builder (`PdfColors.black` on white)
/// with repeating table headers, Arabic RTL layout, and crisp 0.5–1pt borders.
abstract final class ReportPdfBuilder {
  static String formatPiasters(int piasters) =>
      Money.fromPiasters(piasters).formatEgp();

  static String formatStamp(DateTime dt) {
    final String y = dt.year.toString().padLeft(4, '0');
    final String m = dt.month.toString().padLeft(2, '0');
    final String d = dt.day.toString().padLeft(2, '0');
    final String hh = dt.hour.toString().padLeft(2, '0');
    final String mm = dt.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  static Future<Uint8List> buildReportPdf({
    required ReportPdfDocument doc,
    required pw.Font regularFont,
    required pw.Font boldFont,
  }) async {
    final pw.Document pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: regularFont, bold: boldFont),
    );
    final Map<int, pw.TableColumnWidth> colWidths =
        <int, pw.TableColumnWidth>{
          for (int i = 0; i < doc.columnFlex.length; i++)
            i: pw.FlexColumnWidth(doc.columnFlex[i].toDouble()),
        };

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        header: (pw.Context ctx) => pw.Directionality(
          textDirection: pw.TextDirection.rtl,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: <pw.Widget>[
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: <pw.Widget>[
                  pw.Text(
                    doc.businessName,
                    style: pw.TextStyle(font: boldFont, fontSize: 13),
                  ),
                  pw.Directionality(
                    textDirection: pw.TextDirection.ltr,
                    child: pw.Text(
                      formatStamp(doc.issuedAtLocal),
                      style: const pw.TextStyle(fontSize: 8.5),
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                doc.title,
                style: pw.TextStyle(font: boldFont, fontSize: 11),
              ),
              if (doc.subtitle.trim().isNotEmpty)
                pw.Text(
                  doc.subtitle,
                  style: const pw.TextStyle(fontSize: 8.5),
                ),
              pw.SizedBox(height: 6),
              pw.Container(height: 1.0, color: PdfColors.black),
              pw.SizedBox(height: 8),
            ],
          ),
        ),
        footer: (pw.Context ctx) => pw.Directionality(
          textDirection: pw.TextDirection.rtl,
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: <pw.Widget>[
              pw.Text(
                doc.footerNote ?? 'Classico Pro v4 — تقرير أبيض وأسود للطباعة',
                style: const pw.TextStyle(fontSize: 8),
              ),
              pw.Text(
                'صفحة ${ctx.pageNumber} من ${ctx.pagesCount}',
                style: const pw.TextStyle(fontSize: 8),
              ),
            ],
          ),
        ),
        build: (pw.Context _) => <pw.Widget>[
          if (doc.kpiPairs.isNotEmpty)
            pw.Directionality(
              textDirection: pw.TextDirection.rtl,
              child: pw.Wrap(
                spacing: 6,
                runSpacing: 6,
                children: doc.kpiPairs
                    .map(
                      (item) => pw.Container(
                        width: 128,
                        padding: const pw.EdgeInsets.all(6),
                        decoration: pw.BoxDecoration(
                          border: pw.Border.all(
                            color: PdfColors.black,
                            width: 0.7,
                          ),
                        ),
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: <pw.Widget>[
                            pw.Text(
                              item.label,
                              style: const pw.TextStyle(fontSize: 7.5),
                            ),
                            pw.SizedBox(height: 2),
                            pw.Directionality(
                              textDirection: pw.TextDirection.ltr,
                              child: pw.Text(
                                item.value,
                                style: pw.TextStyle(
                                  font: boldFont,
                                  fontSize: 9.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(growable: false),
              ),
            ),
          if (doc.kpiPairs.isNotEmpty) pw.SizedBox(height: 10),
          pw.Directionality(
            textDirection: pw.TextDirection.rtl,
            child: pw.Table(
              border: pw.TableBorder.all(color: PdfColors.black, width: 0.5),
              columnWidths: colWidths,
              children: <pw.TableRow>[
                pw.TableRow(
                  repeat: true,
                  decoration: const pw.BoxDecoration(color: PdfColors.white),
                  children: doc.headers
                      .map(
                        (String h) => pw.Padding(
                          padding: const pw.EdgeInsets.all(4),
                          child: pw.Text(
                            h,
                            style: pw.TextStyle(font: boldFont, fontSize: 8.5),
                            textAlign: pw.TextAlign.center,
                          ),
                        ),
                      )
                      .toList(growable: false),
                ),
                for (final ReportPdfTableRow row in doc.rows)
                  pw.TableRow(
                    children: row.cells
                        .map(
                          (String cell) => pw.Padding(
                            padding: const pw.EdgeInsets.all(4),
                            child: pw.Text(
                              cell,
                              style: pw.TextStyle(
                                font: row.isBold ? boldFont : regularFont,
                                fontSize: 8,
                              ),
                            ),
                          ),
                        )
                        .toList(growable: false),
                  ),
              ],
            ),
          ),
        ],
      ),
    );

    return pdf.save();
  }
}
