import 'dart:typed_data';

import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/printing/pdf_font_loader.dart';
import 'package:classico_pro/core/tournaments/tournament_models.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// Pure monochrome B&W A4 PDF crowning report builder for Tournaments.
/// Zero dark fills that waste toner; crisp Arabic RTL shaping & tabular numbers.
abstract final class TournamentPdfBuilder {
  static Future<Uint8List> buildCrowningPdf({
    required String businessName,
    required TournamentDetailVm detail,
    pw.Font? regularFontOverride,
    pw.Font? boldFontOverride,
  }) async {
    final ({pw.Font regular, pw.Font bold}) fonts =
        (regularFontOverride != null && boldFontOverride != null)
        ? (regular: regularFontOverride, bold: boldFontOverride)
        : await PdfFontLoader().load();

    final pw.Document doc = pw.Document();
    final String dateStr = DateFormat('yyyy/MM/dd HH:mm').format(DateTime.now());
    final Map<String, TournamentPlayerRow> byId = detail.playersById;

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        margin: const pw.EdgeInsets.all(24),
        theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
        build: (pw.Context _) => <pw.Widget>[
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.black, width: 1.5),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: <pw.Widget>[
                pw.Text(
                  businessName,
                  style: pw.TextStyle(font: fonts.bold, fontSize: 16),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  'التقرير الرسمي وتتويج البطولة: ${detail.tournament.title}',
                  style: pw.TextStyle(font: fonts.bold, fontSize: 14),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  '${detail.mode.labelAr} · ${detail.status.labelAr} · $dateStr',
                  style: const pw.TextStyle(fontSize: 10),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),
          // Podium block (strict B&W bordered boxes)
          pw.Row(
            children: <pw.Widget>[
              _podiumBox(
                title: 'المركز الثاني',
                player: detail.runnerUp?.nickname ?? '—',
                bold: fonts.bold,
              ),
              pw.SizedBox(width: 8),
              _podiumBox(
                title: 'البطل (المركز الأول)',
                player: detail.champion?.nickname ?? '—',
                bold: fonts.bold,
                emphasize: true,
              ),
              pw.SizedBox(width: 8),
              _podiumBox(
                title: 'المركز الثالث',
                player: detail.thirdPlace?.nickname ?? '—',
                bold: fonts.bold,
              ),
            ],
          ),
          pw.SizedBox(height: 14),
          // Prizes
          if (detail.prizes.isNotEmpty) ...<pw.Widget>[
            pw.Text(
              'الجوائز المرصودة',
              style: pw.TextStyle(font: fonts.bold, fontSize: 12),
            ),
            pw.SizedBox(height: 4),
            pw.TableHelper.fromTextArray(
              border: pw.TableBorder.all(color: PdfColors.black, width: 0.7),
              headerStyle: pw.TextStyle(font: fonts.bold, fontSize: 10),
              cellStyle: const pw.TextStyle(fontSize: 10),
              headers: const <String>['ملاحظة', 'القيمة', 'المركز'],
              data: detail.prizes
                  .map(
                    (TournamentPrize p) => <String>[
                      p.note,
                      Money.fromPiasters(p.amountPiasters).formatEgp(),
                      p.rankLabel,
                    ],
                  )
                  .toList(growable: false),
            ),
            pw.SizedBox(height: 12),
          ],
          // Financial Summary
          pw.Text(
            'الملخص المالي للبطولة',
            style: pw.TextStyle(font: fonts.bold, fontSize: 12),
          ),
          pw.SizedBox(height: 4),
          pw.TableHelper.fromTextArray(
            border: pw.TableBorder.all(color: PdfColors.black, width: 0.7),
            headerStyle: pw.TextStyle(font: fonts.bold, fontSize: 10),
            cellStyle: const pw.TextStyle(fontSize: 10),
            headers: const <String>[
              'المتبقي المستحق',
              'الصافي المحصّل',
              'المسترد',
              'المعتمدون',
            ],
            data: <List<String>>[
              <String>[
                Money.fromPiasters(
                  detail.summary.remainingReceivablePiasters,
                ).formatEgp(),
                Money.fromPiasters(detail.summary.netRevenuePiasters).formatEgp(),
                Money.fromPiasters(detail.summary.refundedPiasters).formatEgp(),
                '${detail.summary.approvedCount}',
              ],
            ],
          ),
          pw.SizedBox(height: 12),
          // Matches / Referees
          pw.Text(
            'نتائج المباريات والحكام',
            style: pw.TextStyle(font: fonts.bold, fontSize: 12),
          ),
          pw.SizedBox(height: 4),
          pw.TableHelper.fromTextArray(
            border: pw.TableBorder.all(color: PdfColors.black, width: 0.6),
            headerStyle: pw.TextStyle(font: fonts.bold, fontSize: 9),
            cellStyle: const pw.TextStyle(fontSize: 9),
            headers: const <String>[
              'الحكم',
              'النتيجة',
              'الطرف الثاني',
              'الطرف الأول',
              'الجولة',
            ],
            data: detail.matches
                .where((TournamentMatchRow m) => m.isCompleted && !m.isBye)
                .map((TournamentMatchRow m) {
                  final String a = byId[m.playerAId]?.nickname ?? '—';
                  final String b = byId[m.playerBId]?.nickname ?? '—';
                  final String score = m.penaltiesA != null && m.penaltiesB != null
                      ? '${m.scoreA ?? 0}-${m.scoreB ?? 0} (${m.penaltiesA}-${m.penaltiesB})'
                      : '${m.scoreA ?? 0} - ${m.scoreB ?? 0}';
                  return <String>[
                    m.refereeName.isEmpty ? '—' : m.refereeName,
                    score,
                    b,
                    a,
                    '${m.stage == 'group' ? 'مج ${(m.groupIndex ?? 0) + 1} · ' : ''}ج ${m.roundNumber}',
                  ];
                })
                .toList(growable: false),
          ),
          pw.SizedBox(height: 18),
          pw.Align(
            alignment: pw.Alignment.centerLeft,
            child: pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.black, width: 1.5),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(24)),
              ),
              child: pw.Text(
                'اعتماد إدارة الصالة — رسمي',
                style: pw.TextStyle(font: fonts.bold, fontSize: 10),
              ),
            ),
          ),
        ],
      ),
    );
    return doc.save();
  }

  static pw.Widget _podiumBox({
    required String title,
    required String player,
    required pw.Font bold,
    bool emphasize = false,
  }) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(10),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(
            color: PdfColors.black,
            width: emphasize ? 2.0 : 0.9,
          ),
        ),
        child: pw.Column(
          children: <pw.Widget>[
            pw.Text(title, style: const pw.TextStyle(fontSize: 9)),
            pw.SizedBox(height: 4),
            pw.Text(
              player,
              style: pw.TextStyle(font: bold, fontSize: emphasize ? 13 : 11),
            ),
          ],
        ),
      ),
    );
  }

  static Future<bool> printCrowning({
    required String businessName,
    required TournamentDetailVm detail,
  }) async {
    final Uint8List bytes = await buildCrowningPdf(
      businessName: businessName,
      detail: detail,
    );
    return Printing.layoutPdf(
      name: 'tournament_${detail.tournament.publicSlug}.pdf',
      format: PdfPageFormat.a4,
      onLayout: (PdfPageFormat _) async => bytes,
    );
  }
}
