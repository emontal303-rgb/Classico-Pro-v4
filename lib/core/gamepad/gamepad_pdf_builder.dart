import 'dart:typed_data';

import 'package:classico_pro/core/gamepad/gamepad_models.dart';
import 'package:classico_pro/core/printing/pdf_font_loader.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// Pure monochrome B&W A4 PDF technical certificate for Gamepad Diagnostics.
/// Zero dark fills; zero fake telemetry; clean spacing preventing overlap.
abstract final class GamepadPdfBuilder {
  static Future<Uint8List> buildCertificatePdf({
    required String businessName,
    required GamepadScorecard card,
    pw.Font? regularFontOverride,
    pw.Font? boldFontOverride,
  }) async {
    final ({pw.Font regular, pw.Font bold}) fonts =
        (regularFontOverride != null && boldFontOverride != null)
        ? (regular: regularFontOverride, bold: boldFontOverride)
        : await PdfFontLoader().load();

    final pw.Document doc = pw.Document();
    final String dateStr = DateFormat('yyyy/MM/dd HH:mm').format(card.testedAtUtc.toLocal());

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        margin: const pw.EdgeInsets.all(28),
        theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
        build: (pw.Context _) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: <pw.Widget>[
            pw.Container(
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.black, width: 1.5),
              ),
              child: pw.Column(
                children: <pw.Widget>[
                  pw.Text(businessName, style: pw.TextStyle(font: fonts.bold, fontSize: 16)),
                  pw.SizedBox(height: 4),
                  pw.Text('شهادة فحص ومعايرة ذراع تحكم', style: pw.TextStyle(font: fonts.bold, fontSize: 14)),
                  pw.SizedBox(height: 2),
                  pw.Text('${card.controllerName} · $dateStr', style: const pw.TextStyle(fontSize: 10)),
                ],
              ),
            ),
            pw.SizedBox(height: 18),
            pw.Container(
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.black, width: 1.2)),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: <pw.Widget>[
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: <pw.Widget>[
                      pw.Text('التقييم العام', style: const pw.TextStyle(fontSize: 10)),
                      pw.Text(card.ratingLabelAr, style: pw.TextStyle(font: fonts.bold, fontSize: 18)),
                    ],
                  ),
                  pw.Text(
                    '${card.overallScore} / 100',
                    style: pw.TextStyle(font: fonts.bold, fontSize: 22),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 16),
            pw.TableHelper.fromTextArray(
              border: pw.TableBorder.all(color: PdfColors.black, width: 0.7),
              headerStyle: pw.TextStyle(font: fonts.bold, fontSize: 10),
              cellStyle: const pw.TextStyle(fontSize: 10),
              headers: const <String>['الحالة / القراءة', 'البند'],
              data: <List<String>>[
                <String>['${card.passedButtons} / ${card.totalButtons}', 'الخطوات المجتازة'],
                <String>['${card.leftDriftPct.toStringAsFixed(1)}% (${card.leftHealth.labelAr})', 'انحراف الأنالوج الأيسر (L3)'],
                <String>['${card.rightDriftPct.toStringAsFixed(1)}% (${card.rightHealth.labelAr})', 'انحراف الأنالوج الأيمن (R3)'],
                <String>['${card.pollingHz} Hz', 'معدل الاستجابة الفعلي'],
                <String>[card.battery.isAvailable ? '${card.battery.levelLabel} (${card.battery.typeLabel})' : card.battery.levelLabel, 'حالة البطارية (حقيقية)'],
              ],
            ),
            if (card.skippedSteps.isNotEmpty) ...<pw.Widget>[
              pw.SizedBox(height: 10),
              pw.Text(
                'الخطوات المتخطاة: ${card.skippedSteps.join(', ')}',
                style: const pw.TextStyle(fontSize: 9),
              ),
            ],
            pw.Spacer(),
            // Clear bottom seal row with zero overlap against Arabic text
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: <pw.Widget>[
                pw.Text('فحص فني معتمد — Classico Pro', style: const pw.TextStyle(fontSize: 9)),
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.black, width: 1.5),
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(20)),
                  ),
                  child: pw.Text('معتمد', style: pw.TextStyle(font: fonts.bold, fontSize: 10)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    return doc.save();
  }

  static Future<bool> printCertificate({
    required String businessName,
    required GamepadScorecard card,
  }) async {
    final Uint8List bytes = await buildCertificatePdf(
      businessName: businessName,
      card: card,
    );
    return Printing.layoutPdf(
      name: 'gamepad_certificate.pdf',
      format: PdfPageFormat.a4,
      onLayout: (PdfPageFormat _) async => bytes,
    );
  }
}
