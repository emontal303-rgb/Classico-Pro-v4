import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/tournaments/tournament_controller.dart';
import 'package:classico_pro/core/tournaments/tournament_models.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Modal dialog recording a match result, penalties (knockout), & real referee.
Future<void> showDesktopRecordScoreDialog(
  BuildContext context,
  WidgetRef ref,
  TournamentDetailVm detail,
  TournamentMatchRow match,
) async {
  final TextEditingController sACtrl = TextEditingController(text: '${match.scoreA ?? 0}');
  final TextEditingController sBCtrl = TextEditingController(text: '${match.scoreB ?? 0}');
  final TextEditingController pACtrl = TextEditingController(text: match.penaltiesA?.toString() ?? '');
  final TextEditingController pBCtrl = TextEditingController(text: match.penaltiesB?.toString() ?? '');
  final TextEditingController refCtrl = TextEditingController(text: match.refereeName);
  final Map<String, TournamentPlayerRow> byId = detail.playersById;

  await showDialog<void>(
    context: context,
    builder: (BuildContext ctx) => AlertDialog(
      title: const Text('تسجيل نتيجة المباراة والحكم'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: sACtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: byId[match.playerAId]?.nickname ?? 'اللاعب A'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: sBCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(labelText: byId[match.playerBId]?.nickname ?? 'اللاعب B'),
                  ),
                ),
              ],
            ),
            if (match.stage == 'knockout') ...<Widget>[
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: pACtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'ترجيح A (عند التعادل)'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: pBCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'ترجيح B (عند التعادل)'),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            TextField(
              controller: refCtrl,
              decoration: InputDecoration(
                labelText: 'اسم حكم اللقاء (Referee)',
                prefixIcon: AppIcons.build(AppIcons.user, size: 18),
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('إلغاء')),
        FilledButton(
          onPressed: () async {
            try {
              await ref.read(tournamentsProvider.notifier).recordMatchResult(
                tournamentId: detail.tournament.id,
                matchId: match.id,
                scoreA: int.tryParse(sACtrl.text.trim()) ?? 0,
                scoreB: int.tryParse(sBCtrl.text.trim()) ?? 0,
                penaltiesA: int.tryParse(pACtrl.text.trim()),
                penaltiesB: int.tryParse(pBCtrl.text.trim()),
                refereeName: refCtrl.text,
              );
              if (ctx.mounted) Navigator.of(ctx).pop();
            } on Exception catch (e) {
              if (context.mounted) ref.read(toastProvider.notifier).error('$e');
            }
          },
          child: const Text('حفظ النتيجة'),
        ),
      ],
    ),
  );
  sACtrl.dispose();
  sBCtrl.dispose();
  pACtrl.dispose();
  pBCtrl.dispose();
  refCtrl.dispose();
}
