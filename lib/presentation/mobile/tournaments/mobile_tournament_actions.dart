import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/tournaments/tournament_controller.dart';
import 'package:classico_pro/core/tournaments/tournament_models.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Touch-first Mobile bottom sheets for Tournaments (0% desktop imports!).
Future<void> showMobileCreateTournamentSheet(
  BuildContext context,
  WidgetRef ref,
) async {
  final TextEditingController titleCtrl = TextEditingController();
  final TextEditingController feeCtrl = TextEditingController(text: '50');
  TournamentMode mode = TournamentMode.cup;
  int maxPlayers = 8;
  int groupsCount = 2;
  int playersPerGroup = 4;
  const int qualifiersCount = 4;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (BuildContext ctx) => StatefulBuilder(
      builder: (BuildContext _, StateSetter setLocal) => SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            16,
            16,
            16,
            16 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text('بطولة جديدة', style: Theme.of(ctx).textTheme.titleMedium),
                const SizedBox(height: 12),
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'اسم البطولة')),
                const SizedBox(height: 10),
                DropdownButtonFormField<TournamentMode>(
                  initialValue: mode,
                  decoration: const InputDecoration(labelText: 'النظام'),
                  items: TournamentMode.values
                      .map((TournamentMode m) => DropdownMenuItem<TournamentMode>(value: m, child: Text(m.labelAr)))
                      .toList(growable: false),
                  onChanged: (TournamentMode? v) {
                    if (v != null) setLocal(() => mode = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: feeCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'رسم الاشتراك (ج)'),
                ),
                if (mode == TournamentMode.groupsKnockout) ...<Widget>[
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: groupsCount,
                          decoration: const InputDecoration(labelText: 'مجموعات'),
                          items: const <int>[2, 4]
                              .map((int n) => DropdownMenuItem<int>(value: n, child: Text('$n')))
                              .toList(growable: false),
                          onChanged: (int? v) {
                            if (v != null) setLocal(() => groupsCount = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: playersPerGroup,
                          decoration: const InputDecoration(labelText: 'لاعب/مجموعة'),
                          items: const <int>[3, 4, 5, 6]
                              .map((int n) => DropdownMenuItem<int>(value: n, child: Text('$n')))
                              .toList(growable: false),
                          onChanged: (int? v) {
                            if (v != null) setLocal(() => playersPerGroup = v);
                          },
                        ),
                      ),
                    ],
                  ),
                ] else ...<Widget>[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    initialValue: maxPlayers,
                    decoration: const InputDecoration(labelText: 'عدد اللاعبين'),
                    items: const <int>[4, 8, 16, 32]
                        .map((int n) => DropdownMenuItem<int>(value: n, child: Text('$n')))
                        .toList(growable: false),
                    onChanged: (int? v) {
                      if (v != null) setLocal(() => maxPlayers = v);
                    },
                  ),
                ],
                const SizedBox(height: 14),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: FilledButton(
                    onPressed: () async {
                      try {
                        final String raw = feeCtrl.text.trim();
                        final int fee = raw.isEmpty ? 0 : Money.parseEgp(raw).piasters;
                        await ref.read(tournamentsProvider.notifier).createTournament(
                          title: titleCtrl.text,
                          mode: mode,
                          entryFeePiasters: fee,
                          maxPlayers: maxPlayers,
                          groupsCount: groupsCount,
                          playersPerGroup: playersPerGroup,
                          qualifiersCount: qualifiersCount,
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      } on Exception catch (e) {
                        if (context.mounted) ref.read(toastProvider.notifier).error('$e');
                      }
                    },
                    child: const Text('إنشاء البطولة'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  titleCtrl.dispose();
  feeCtrl.dispose();
}

Future<void> showMobileRecordMatchSheet(
  BuildContext context,
  WidgetRef ref,
  TournamentDetailVm detail,
  TournamentMatchRow match,
) async {
  final TextEditingController aCtrl = TextEditingController(text: '${match.scoreA ?? 0}');
  final TextEditingController bCtrl = TextEditingController(text: '${match.scoreB ?? 0}');
  final TextEditingController penACtrl = TextEditingController(text: match.penaltiesA?.toString() ?? '');
  final TextEditingController penBCtrl = TextEditingController(text: match.penaltiesB?.toString() ?? '');
  final TextEditingController refCtrl = TextEditingController(text: match.refereeName);
  final bool isKnockout = match.stage == 'knockout';
  final Map<String, TournamentPlayerRow> byId = detail.playersById;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (BuildContext ctx) => SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          16,
          16,
          16,
          16 + MediaQuery.viewInsetsOf(ctx).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text('تسجيل النتيجة والحكم', style: Theme.of(ctx).textTheme.titleMedium),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: aCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: byId[match.playerAId]?.nickname ?? 'A'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: bCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: byId[match.playerBId]?.nickname ?? 'B'),
                    ),
                  ),
                ],
              ),
              if (isKnockout) ...<Widget>[
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: penACtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'ترجيح A (عند التعادل)'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: penBCtrl,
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
                decoration: const InputDecoration(labelText: 'اسم حكم اللقاء'),
              ),
              const SizedBox(height: 14),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: FilledButton(
                  onPressed: () async {
                    try {
                      await ref.read(tournamentsProvider.notifier).recordMatchResult(
                        tournamentId: detail.tournament.id,
                        matchId: match.id,
                        scoreA: int.tryParse(aCtrl.text.trim()) ?? 0,
                        scoreB: int.tryParse(bCtrl.text.trim()) ?? 0,
                        penaltiesA: int.tryParse(penACtrl.text.trim()),
                        penaltiesB: int.tryParse(penBCtrl.text.trim()),
                        refereeName: refCtrl.text,
                      );
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    } on Exception catch (e) {
                      if (context.mounted) ref.read(toastProvider.notifier).error('$e');
                    }
                  },
                  child: const Text('حفظ النتيجة'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  aCtrl.dispose();
  bCtrl.dispose();
  penACtrl.dispose();
  penBCtrl.dispose();
  refCtrl.dispose();
}

Future<void> showMobileQrSheet(
  BuildContext context,
  WidgetRef ref,
  String title,
  String url,
) async {
  final AppTokens t = AppTokens.of(context);
  await showModalBottomSheet<void>(
    context: context,
    builder: (BuildContext ctx) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsetsDirectional.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text('رابط تسجيل $title', style: Theme.of(ctx).textTheme.titleMedium),
            const SizedBox(height: 12),
            Semantics(
              label: 'رمز QR للتسجيل العام في بطولة $title',
              image: true,
              child: Container(
                padding: const EdgeInsetsDirectional.all(10),
                decoration: BoxDecoration(
                  // Optical scanner contrast requires crisp white/black QR regardless of theme.
                  color: const Color(0xFFFFFFFF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: QrImageView(
                  data: url,
                  size: 180,
                  backgroundColor: const Color(0xFFFFFFFF),
                  eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Color(0xFF000000)),
                  dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Color(0xFF000000)),
                ),
              ),
            ),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: double.infinity, minHeight: 48),
              child: FilledButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: url));
                  if (ctx.mounted) {
                    ref.read(toastProvider.notifier).success('تم نسخ الرابط.');
                    Navigator.of(ctx).pop();
                  }
                },
                icon: AppIcons.build(AppIcons.copy, size: 18, color: t.onAccent),
                label: const Text('نسخ رابط التسجيل العام'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
