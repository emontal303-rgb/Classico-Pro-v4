import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/icons/brand_assets.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/tournaments/tournament_controller.dart';
import 'package:classico_pro/core/tournaments/tournament_models.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

export 'package:classico_pro/presentation/desktop/tournaments/desktop_tournament_score_dialog.dart';

int _parsePiastersOrZero(String raw) {
  final String trimmed = raw.trim();
  if (trimmed.isEmpty) return 0;
  return Money.parseEgp(trimmed).piasters;
}

/// Modal dialog for creating a new tournament (Cup, League, or Groups+KO).
Future<void> showDesktopCreateTournamentDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  final TextEditingController titleCtrl = TextEditingController();
  final TextEditingController feeCtrl = TextEditingController(text: '50');
  final TextEditingController prize1Ctrl = TextEditingController();
  final TextEditingController instapayCtrl = TextEditingController();
  final TextEditingController walletCtrl = TextEditingController();
  TournamentMode mode = TournamentMode.cup;
  int maxPlayers = 8;
  int groupsCount = 2;
  int playersPerGroup = 4;
  int qualifiersCount = 4;

  await showDialog<void>(
    context: context,
    builder: (BuildContext ctx) => StatefulBuilder(
      builder: (BuildContext _, StateSetter setLocal) => AlertDialog(
        title: const Text('إنشاء بطولة جديدة'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: 'اسم البطولة')),
                const SizedBox(height: 10),
                DropdownButtonFormField<TournamentMode>(
                  initialValue: mode,
                  decoration: const InputDecoration(labelText: 'نظام البطولة'),
                  items: TournamentMode.values
                      .map((TournamentMode m) => DropdownMenuItem<TournamentMode>(value: m, child: Text(m.labelAr)))
                      .toList(growable: false),
                  onChanged: (TournamentMode? v) {
                    if (v != null) setLocal(() => mode = v);
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: feeCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'رسم الاشتراك (ج)'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    if (mode != TournamentMode.groupsKnockout)
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: maxPlayers,
                          decoration: const InputDecoration(labelText: 'عدد اللاعبين'),
                          items: const <int>[4, 8, 16, 32, 64]
                              .map((int n) => DropdownMenuItem<int>(value: n, child: Text('$n')))
                              .toList(growable: false),
                          onChanged: (int? v) {
                            if (v != null) setLocal(() => maxPlayers = v);
                          },
                        ),
                      ),
                  ],
                ),
                if (mode == TournamentMode.groupsKnockout) ...<Widget>[
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: groupsCount,
                          decoration: const InputDecoration(labelText: 'المجموعات'),
                          items: const <int>[2, 4, 8]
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
                          decoration: const InputDecoration(labelText: 'لكل مجموعة'),
                          items: const <int>[3, 4, 5, 6]
                              .map((int n) => DropdownMenuItem<int>(value: n, child: Text('$n')))
                              .toList(growable: false),
                          onChanged: (int? v) {
                            if (v != null) setLocal(() => playersPerGroup = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: qualifiersCount,
                          decoration: const InputDecoration(labelText: 'المتأهلون'),
                          items: const <int>[2, 4, 8, 16]
                              .map((int n) => DropdownMenuItem<int>(value: n, child: Text('$n')))
                              .toList(growable: false),
                          onChanged: (int? v) {
                            if (v != null) setLocal(() => qualifiersCount = v);
                          },
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: prize1Ctrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'جائزة المركز الأول (اختياري)'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(child: TextField(controller: instapayCtrl, decoration: const InputDecoration(labelText: 'حساب InstaPay'))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: walletCtrl, decoration: const InputDecoration(labelText: 'رقم محفظة'))),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () async {
              try {
                final int fee = _parsePiastersOrZero(feeCtrl.text);
                final int prize1 = _parsePiastersOrZero(prize1Ctrl.text);
                await ref.read(tournamentsProvider.notifier).createTournament(
                  title: titleCtrl.text,
                  mode: mode,
                  entryFeePiasters: fee,
                  maxPlayers: maxPlayers,
                  groupsCount: groupsCount,
                  playersPerGroup: playersPerGroup,
                  qualifiersCount: qualifiersCount,
                  prizes: prize1 > 0
                      ? <TournamentPrize>[TournamentPrize(rankLabel: 'المركز الأول', amountPiasters: prize1)]
                      : const <TournamentPrize>[],
                  paymentConfig: TournamentPaymentConfig(
                    allowCash: true,
                    instapayHandle: instapayCtrl.text,
                    walletNumber: walletCtrl.text,
                  ),
                );
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (context.mounted) ref.read(toastProvider.notifier).success('تم إنشاء البطولة.');
              } on Exception catch (e) {
                if (context.mounted) ref.read(toastProvider.notifier).error('$e');
              }
            },
            child: const Text('إنشاء'),
          ),
        ],
      ),
    ),
  );
  titleCtrl.dispose();
  feeCtrl.dispose();
  prize1Ctrl.dispose();
  instapayCtrl.dispose();
  walletCtrl.dispose();
}

/// Modal dialog for adding a manual player with non-taken curated logo picker.
Future<void> showDesktopAddPlayerDialog(
  BuildContext context,
  WidgetRef ref,
  TournamentDetailVm detail,
) async {
  final TextEditingController nameCtrl = TextEditingController();
  final TextEditingController nickCtrl = TextEditingController();
  final TextEditingController phoneCtrl = TextEditingController();
  final TextEditingController paidCtrl = TextEditingController(
    text: Money.fromPiasters(detail.tournament.entryFeePiasters).formatEgp(withCurrency: false),
  );
  final Set<int> taken = detail.takenLogoIds;
  int selectedLogo = 0;
  for (int i = 0; i < BrandAssets.curatedLogoCount; i++) {
    if (!taken.contains(i)) {
      selectedLogo = i;
      break;
    }
  }
  String method = 'cash';

  await showDialog<void>(
    context: context,
    builder: (BuildContext ctx) => StatefulBuilder(
      builder: (BuildContext _, StateSetter setLocal) => AlertDialog(
        title: const Text('إضافة لاعب يدوياً'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TextField(controller: nickCtrl, decoration: const InputDecoration(labelText: 'اللقب / اسم العرض *')),
                const SizedBox(height: 8),
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'الاسم الكامل')),
                const SizedBox(height: 8),
                TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'رقم الهاتف')),
                const SizedBox(height: 8),
                if (detail.tournament.entryFeePiasters > 0)
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: paidCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'المبلغ المدفوع (ج)'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: method,
                          decoration: const InputDecoration(labelText: 'الطريقة'),
                          items: const <DropdownMenuItem<String>>[
                            DropdownMenuItem<String>(value: 'cash', child: Text('نقدي')),
                            DropdownMenuItem<String>(value: 'instapay', child: Text('إنستاباي')),
                            DropdownMenuItem<String>(value: 'wallet', child: Text('محفظة')),
                          ],
                          onChanged: (String? v) {
                            if (v != null) setLocal(() => method = v);
                          },
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 12),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text('اختر الشعار (المتاح فقط):', style: Theme.of(context).textTheme.labelMedium),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 110,
                  child: GridView.builder(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 8,
                      mainAxisSpacing: 4,
                      crossAxisSpacing: 4,
                    ),
                    itemCount: BrandAssets.curatedLogoCount,
                    itemBuilder: (BuildContext _, int i) {
                      final bool isTaken = taken.contains(i);
                      final bool isSel = selectedLogo == i;
                      final AppTokens t = AppTokens.of(context);
                      final String label = isTaken
                          ? 'شعار ${i + 1} (محجوز)'
                          : (isSel ? 'شعار ${i + 1} (محدد)' : 'شعار ${i + 1}');
                      return Semantics(
                        button: true,
                        enabled: !isTaken,
                        selected: isSel,
                        label: label,
                        child: Tooltip(
                          message: label,
                          child: InkWell(
                            onTap: isTaken ? null : () => setLocal(() => selectedLogo = i),
                            child: Opacity(
                              opacity: isTaken ? 0.35 : 1.0,
                              child: Stack(
                                fit: StackFit.expand,
                                children: <Widget>[
                                  Container(
                                    padding: const EdgeInsetsDirectional.all(3),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: isSel ? t.accent : t.borderSubtle,
                                        width: isSel ? 2 : 1,
                                      ),
                                    ),
                                    child: ExcludeSemantics(
                                      child: BrandAssets.svgAsset(
                                        BrandAssets.curatedLogoPath(i),
                                        size: 22,
                                      ),
                                    ),
                                  ),
                                  if (isSel || isTaken)
                                    PositionedDirectional(
                                      top: 1,
                                      end: 1,
                                      child: AppIcons.build(
                                        isTaken ? AppIcons.lockSimple : AppIcons.check,
                                        size: 10,
                                        color: isTaken ? t.textMuted : t.accent,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () async {
              try {
                final int paid = detail.tournament.entryFeePiasters == 0
                    ? 0
                    : _parsePiastersOrZero(paidCtrl.text);
                await ref.read(tournamentsProvider.notifier).addManualPlayer(
                  tournamentId: detail.tournament.id,
                  fullName: nameCtrl.text,
                  nickname: nickCtrl.text,
                  phone: phoneCtrl.text,
                  logoId: selectedLogo,
                  paidPiasters: paid,
                  paymentMethod: method,
                );
                if (ctx.mounted) Navigator.of(ctx).pop();
              } on Exception catch (e) {
                if (context.mounted) ref.read(toastProvider.notifier).error('$e');
              }
            },
            child: const Text('حفظ اللاعب'),
          ),
        ],
      ),
    ),
  );
  nameCtrl.dispose();
  nickCtrl.dispose();
  phoneCtrl.dispose();
  paidCtrl.dispose();
}
