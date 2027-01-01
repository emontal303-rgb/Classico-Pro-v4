import 'dart:typed_data';

import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/printing/pdf_font_loader.dart';
import 'package:classico_pro/core/tournaments/tournament_models.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// Luxury A4 B&W PDF crowning certificate inspired by legacy `Classico app`'s
/// `buildCrowningReportHTML`: double-bordered frame, elevated podium with rank
/// medallions, winners & prizes table, financial summary, matches/referees,
/// and official double-ring seal stamp (zero heavy dark toner fills).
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

    String prizeForRank(String keyword, String fallback) {
      for (final TournamentPrize p in detail.prizes) {
        if (p.rankLabel.contains(keyword)) {
          final String amt = Money.fromPiasters(p.amountPiasters).formatEgp();
          return p.note.trim().isEmpty ? amt : '$amt (${p.note.trim()})';
        }
      }
      return fallback;
    }

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        margin: const pw.EdgeInsets.all(22),
        theme: pw.ThemeData.withFont(base: fonts.regular, bold: fonts.bold),
        build: (pw.Context _) => <pw.Widget>[
          _buildCertificateFrame(
            businessName: businessName,
            detail: detail,
            dateStr: dateStr,
            bold: fonts.bold,
            prizeForRank: prizeForRank,
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            'الملخص المالي للبطولة',
            style: pw.TextStyle(font: fonts.bold, fontSize: 12),
          ),
          pw.SizedBox(height: 4),
          pw.TableHelper.fromTextArray(
            border: pw.TableBorder.all(color: PdfColors.black, width: 0.7),
            headerStyle: pw.TextStyle(font: fonts.bold, fontSize: 10),
            cellStyle: const pw.TextStyle(fontSize: 10),
            cellAlignment: pw.Alignment.center,
            headers: const <String>['المتبقي المستحق', 'الصافي المحصّل', 'المسترد', 'المعتمدون'],
            data: <List<String>>[
              <String>[
                Money.fromPiasters(detail.summary.remainingReceivablePiasters).formatEgp(),
                Money.fromPiasters(detail.summary.netRevenuePiasters).formatEgp(),
                Money.fromPiasters(detail.summary.refundedPiasters).formatEgp(),
                '${detail.summary.approvedCount}',
              ],
            ],
          ),
          pw.SizedBox(height: 14),
          pw.Text(
            'نتائج المباريات والحكام',
            style: pw.TextStyle(font: fonts.bold, fontSize: 12),
          ),
          pw.SizedBox(height: 4),
          pw.TableHelper.fromTextArray(
            border: pw.TableBorder.all(color: PdfColors.black, width: 0.6),
            headerStyle: pw.TextStyle(font: fonts.bold, fontSize: 9),
            cellStyle: const pw.TextStyle(fontSize: 9),
            cellAlignment: pw.Alignment.center,
            headers: const <String>['الحكم', 'النتيجة', 'الطرف الثاني', 'الطرف الأول', 'الجولة'],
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
        ],
      ),
    );
    return doc.save();
  }

  static pw.Widget _buildCertificateFrame({
    required String businessName,
    required TournamentDetailVm detail,
    required String dateStr,
    required pw.Font bold,
    required String Function(String keyword, String fallback) prizeForRank,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(4),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.black, width: 2.2),
      ),
      child: pw.Container(
        padding: const pw.EdgeInsets.all(16),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.black, width: 0.8),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: <pw.Widget>[
            pw.Center(
              child: pw.Column(
                children: <pw.Widget>[
                  pw.Text(
                    businessName,
                    style: pw.TextStyle(font: bold, fontSize: 15, letterSpacing: 0.5),
                  ),
                  pw.SizedBox(height: 6),
                  pw.Container(width: 240, height: 1.2, color: PdfColors.black),
                  pw.SizedBox(height: 8),
                  pw.Text(
                    'التقرير الرسمي لتتويج أبطال الصالة',
                    style: pw.TextStyle(font: bold, fontSize: 18),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    'بطولة "${detail.tournament.title}"',
                    style: pw.TextStyle(font: bold, fontSize: 16),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    '${detail.mode.labelAr} · ${detail.status.labelAr} · $dateStr',
                    style: const pw.TextStyle(fontSize: 9.5),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 18),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: <pw.Widget>[
                _podiumBox(
                  medal: '2',
                  title: 'المركز الثاني (الوصيف)',
                  player: detail.runnerUp,
                  bold: bold,
                  heightPad: 10,
                ),
                pw.SizedBox(width: 10),
                _podiumBox(
                  medal: '1',
                  title: 'البطل والمركز الأول',
                  player: detail.champion,
                  bold: bold,
                  emphasize: true,
                  heightPad: 18,
                ),
                pw.SizedBox(width: 10),
                _podiumBox(
                  medal: '3',
                  title: 'المركز الثالث',
                  player: detail.thirdPlace,
                  bold: bold,
                  heightPad: 10,
                ),
              ],
            ),
            pw.SizedBox(height: 18),
            pw.Center(
              child: pw.Text(
                'تفاصيل الجوائز والتكريم',
                style: pw.TextStyle(font: bold, fontSize: 13),
              ),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              border: pw.TableBorder.all(color: PdfColors.black, width: 0.9),
              headerDecoration: const pw.BoxDecoration(
                border: pw.Border(
                  bottom: pw.BorderSide(color: PdfColors.black, width: 1.4),
                ),
              ),
              headerStyle: pw.TextStyle(font: bold, fontSize: 10),
              cellStyle: const pw.TextStyle(fontSize: 10),
              cellAlignment: pw.Alignment.center,
              headers: const <String>['الجائزة المحددة', 'اللاعب (الاسم الكامل)', 'المركز'],
              data: <List<String>>[
                <String>[prizeForRank('أول', 'ميدالية ذهبية'), _formatPlayerCell(detail.champion), 'المركز الأول'],
                <String>[prizeForRank('ثان', 'ميدالية فضية'), _formatPlayerCell(detail.runnerUp), 'المركز الثاني'],
                <String>[prizeForRank('ثالث', 'ميدالية برونزية'), _formatPlayerCell(detail.thirdPlace), 'المركز الثالث'],
              ],
            ),
            pw.SizedBox(height: 16),
            _buildStampFooter(
              businessName: businessName,
              publicSlug: detail.tournament.publicSlug,
              dateStr: dateStr,
              bold: bold,
            ),
          ],
        ),
      ),
    );
  }

  static pw.Widget _buildStampFooter({
    required String businessName,
    required String publicSlug,
    required String dateStr,
    required pw.Font bold,
  }) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: <pw.Widget>[
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: <pw.Widget>[
            pw.Text('تاريخ الإصدار: $dateStr', style: const pw.TextStyle(fontSize: 9.5)),
            pw.SizedBox(height: 2),
            pw.Text('المرجع: $publicSlug', style: const pw.TextStyle(fontSize: 8.5)),
          ],
        ),
        pw.Column(
          children: <pw.Widget>[
            pw.Text('اعتماد إدارة الصالة', style: pw.TextStyle(font: bold, fontSize: 8.5)),
            pw.SizedBox(height: 4),
            pw.Container(
              width: 118,
              height: 62,
              padding: const pw.EdgeInsets.all(3),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.black, width: 1.8),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(32)),
              ),
              child: pw.Container(
                alignment: pw.Alignment.center,
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.black, width: 0.7),
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(28)),
                ),
                child: pw.Column(
                  mainAxisSize: pw.MainAxisSize.min,
                  children: <pw.Widget>[
                    pw.Text('CLASSICO PRO', style: pw.TextStyle(font: bold, fontSize: 7.5)),
                    pw.Text(businessName, maxLines: 1, style: pw.TextStyle(font: bold, fontSize: 8)),
                    pw.Text('اعتماد رسمي', style: const pw.TextStyle(fontSize: 7.5)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  static String _formatPlayerCell(TournamentPlayerRow? p) {
    if (p == null) return '—';
    final String full = p.fullName.trim();
    return full.isEmpty || full == p.nickname ? p.nickname : '${p.nickname} ($full)';
  }

  static pw.Widget _podiumBox({
    required String medal,
    required String title,
    required TournamentPlayerRow? player,
    required pw.Font bold,
    bool emphasize = false,
    double heightPad = 12,
  }) {
    return pw.Expanded(
      child: pw.Container(
        padding: pw.EdgeInsets.symmetric(horizontal: 8, vertical: heightPad),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.black, width: emphasize ? 2.0 : 1.0),
        ),
        child: pw.Column(
          children: <pw.Widget>[
            pw.Container(
              width: emphasize ? 34 : 26,
              height: emphasize ? 34 : 26,
              alignment: pw.Alignment.center,
              decoration: pw.BoxDecoration(
                shape: pw.BoxShape.circle,
                border: pw.Border.all(color: PdfColors.black, width: emphasize ? 1.8 : 1.0),
              ),
              child: pw.Text(medal, style: pw.TextStyle(font: bold, fontSize: emphasize ? 15 : 12)),
            ),
            pw.SizedBox(height: 6),
            pw.Text(
              player?.nickname ?? '—',
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(font: bold, fontSize: emphasize ? 14 : 11.5),
            ),
            if (player != null &&
                player.fullName.trim().isNotEmpty &&
                player.fullName.trim() != player.nickname)
              pw.Text(
                player.fullName.trim(),
                textAlign: pw.TextAlign.center,
                style: const pw.TextStyle(fontSize: 8.5),
              ),
            pw.SizedBox(height: 3),
            pw.Text(title, style: const pw.TextStyle(fontSize: 8.5)),
          ],
        ),
      ),
    );
  }

  static Future<bool> printCrowning({
    required String businessName,
    required TournamentDetailVm detail,
  }) async {
    final Uint8List bytes = await buildCrowningPdf(businessName: businessName, detail: detail);
    return Printing.layoutPdf(
      name: 'tournament_${detail.tournament.publicSlug}.pdf',
      format: PdfPageFormat.a4,
      onLayout: (PdfPageFormat _) async => bytes,
    );
  }
}
