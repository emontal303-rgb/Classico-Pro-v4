import 'dart:async';

import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/icons/brand_assets.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/tournaments/tournament_controller.dart';
import 'package:classico_pro/core/tournaments/tournament_models.dart';
import 'package:classico_pro/core/tournaments/tournament_pdf_builder.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/mobile/tournaments/mobile_tournament_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Touch-first Android Tournaments screen (≥48dp buttons, 0% desktop imports).
class MobileTournamentsSheet extends ConsumerStatefulWidget {
  const MobileTournamentsSheet({super.key});

  @override
  ConsumerState<MobileTournamentsSheet> createState() =>
      _MobileTournamentsSheetState();
}

class _MobileTournamentsSheetState
    extends ConsumerState<MobileTournamentsSheet> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() => ref.read(tournamentsProvider.notifier).refresh());
  }

  Future<void> _confirmDeleteTournament(TournamentDetailVm d) async {
    final AppTokens t = AppTokens.of(context);
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('حذف البطولة'),
        content: Text(
          'هل تريد حذف بطولة «${d.tournament.title}»؟\n'
          'سيتم رد جميع المدفوعات لحساباتها الأصلية بقيد عكسي.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: t.danger,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف البطولة'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(tournamentsProvider.notifier).deleteTournament(d.tournament.id);
      if (mounted) {
        ref.read(toastProvider.notifier).success('تم حذف البطولة ورد المدفوعات بنجاح.');
      }
    } on Exception catch (e) {
      if (mounted) ref.read(toastProvider.notifier).error('$e');
    }
  }

  Future<void> _addQuickPlayer(TournamentDetailVm d) async {
    final TextEditingController nickCtrl = TextEditingController();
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text('إضافة لاعب', style: Theme.of(ctx).textTheme.titleMedium),
              const SizedBox(height: 10),
              TextField(controller: nickCtrl, decoration: const InputDecoration(labelText: 'اللقب / الاسم')),
              const SizedBox(height: 12),
              SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: () async {
                    try {
                      await ref.read(tournamentsProvider.notifier).addManualPlayer(
                        tournamentId: d.tournament.id,
                        fullName: nickCtrl.text,
                        nickname: nickCtrl.text,
                        paidPiasters: d.tournament.entryFeePiasters,
                      );
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    } on Exception catch (e) {
                      if (mounted) ref.read(toastProvider.notifier).error('$e');
                    }
                  },
                  child: const Text('إضافة'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    nickCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    final TournamentsState st = ref.watch(tournamentsProvider);
    final TournamentDetailVm? d = st.selectedDetail;
    final StaffSession? session = ref.watch(activeStaffSessionProvider);
    final bool isAdmin = session?.isAdmin ?? false;
    final String businessName = session?.businessName ?? 'Classico Pro';

    return Scaffold(
      appBar: AppBar(
        title: const Text('البطولات'),
        actions: <Widget>[
          if (d != null && isAdmin)
            IconButton(
              tooltip: 'حذف البطولة ورد المدفوعات',
              onPressed: () => unawaited(_confirmDeleteTournament(d)),
              icon: AppIcons.build(AppIcons.delete, size: 22, color: t.danger),
            ),
          IconButton(
            tooltip: 'بطولة جديدة',
            onPressed: () => unawaited(showMobileCreateTournamentSheet(context, ref)),
            icon: AppIcons.build(AppIcons.add, size: 22),
          ),
        ],
      ),
      body: SafeArea(
        child: st.tournaments.isEmpty
            ? Center(
                child: FilledButton.icon(
                  onPressed: () => unawaited(showMobileCreateTournamentSheet(context, ref)),
                  icon: AppIcons.build(AppIcons.trophy, size: 18, color: t.onAccent),
                  label: const Text('إنشاء أول بطولة'),
                ),
              )
            : Column(
                children: <Widget>[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    child: Row(
                      children: <Widget>[
                        for (final TournamentRow r in st.tournaments)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: ChoiceChip(
                              label: Text(r.title),
                              selected: r.id == st.selectedId,
                              selectedColor: t.accentSoft,
                              onSelected: (_) => ref
                                  .read(tournamentsProvider.notifier)
                                  .selectTournament(r.id),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (d != null)
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsetsDirectional.all(14),
                        children: <Widget>[
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: <Widget>[
                              Chip(label: Text(d.status.labelAr)),
                              Chip(
                                label: Text(
                                  'الصافي: ${Money.fromPiasters(d.summary.netRevenuePiasters).formatEgp()}',
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => unawaited(
                                  showMobileQrSheet(
                                    context,
                                    ref,
                                    d.tournament.title,
                                    st.publicRegistrationUrl(d.tournament.publicSlug),
                                  ),
                                ),
                                icon: AppIcons.build(AppIcons.share, size: 16),
                                label: const Text('QR'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () async {
                                  try {
                                    await TournamentPdfBuilder.printCrowning(
                                      businessName: businessName,
                                      detail: d,
                                    );
                                  } on Exception catch (e) {
                                    if (context.mounted) ref.read(toastProvider.notifier).error('$e');
                                  }
                                },
                                icon: AppIcons.build(AppIcons.print, size: 16),
                                label: const Text('تتويج PDF'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: SizedBox(
                                  height: 48,
                                  child: FilledButton.icon(
                                    onPressed: () => unawaited(_addQuickPlayer(d)),
                                    icon: AppIcons.build(AppIcons.userPlus, size: 18, color: t.onAccent),
                                    label: const Text('إضافة لاعب'),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              if (d.status == TournamentStatus.registration)
                                Expanded(
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(minHeight: 48),
                                    child: OutlinedButton.icon(
                                      onPressed: () async {
                                        try {
                                          await ref.read(tournamentsProvider.notifier).startTournament(d.tournament.id);
                                        } on Exception catch (e) {
                                          if (context.mounted) ref.read(toastProvider.notifier).error('$e');
                                        }
                                      },
                                      icon: AppIcons.build(AppIcons.play, size: 18),
                                      label: const Text('بدء'),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text('اللاعبون (${d.summary.approvedCount})', style: Theme.of(context).textTheme.titleSmall),
                          for (final TournamentPlayerRow p in d.players.where((p) => p.deletedAt == null && p.approvalStatus != 'rejected'))
                            ListTile(
                              minTileHeight: 52,
                              leading: BrandAssets.svgAsset(BrandAssets.curatedLogoPath(p.logoId), size: 28),
                              title: Text(p.nickname),
                              subtitle: Text(
                                p.approvalStatus == 'pending'
                                    ? 'معلّق'
                                    : (d.tournament.entryFeePiasters > p.paidPiasters
                                        ? 'متبقي: ${Money.fromPiasters(d.tournament.entryFeePiasters - p.paidPiasters).formatEgp()}'
                                        : 'معتمد'),
                              ),
                              trailing: Wrap(
                                spacing: 4,
                                children: <Widget>[
                                  if (p.approvalStatus == 'pending') ...<Widget>[
                                    TextButton(
                                      onPressed: () async {
                                        try {
                                          await ref.read(tournamentsProvider.notifier).approvePendingPlayer(
                                            tournamentId: d.tournament.id,
                                            playerId: p.id,
                                            paidPiasters: d.tournament.entryFeePiasters,
                                          );
                                        } on Exception catch (e) {
                                          if (context.mounted) ref.read(toastProvider.notifier).error('$e');
                                        }
                                      },
                                      child: const Text('قبول'),
                                    ),
                                    TextButton(
                                      onPressed: () async {
                                        try {
                                          await ref.read(tournamentsProvider.notifier).rejectPendingPlayer(
                                            tournamentId: d.tournament.id,
                                            playerId: p.id,
                                          );
                                        } on Exception catch (e) {
                                          if (context.mounted) ref.read(toastProvider.notifier).error('$e');
                                        }
                                      },
                                      child: const Text('رفض'),
                                    ),
                                  ] else if (d.tournament.entryFeePiasters > p.paidPiasters)
                                    TextButton(
                                      onPressed: () async {
                                        try {
                                          await ref.read(tournamentsProvider.notifier).collectRemainingPayment(
                                            tournamentId: d.tournament.id,
                                            playerId: p.id,
                                            amountPiasters: d.tournament.entryFeePiasters - p.paidPiasters,
                                          );
                                        } on Exception catch (e) {
                                          if (context.mounted) ref.read(toastProvider.notifier).error('$e');
                                        }
                                      },
                                      child: const Text('تحصيل'),
                                    ),
                                ],
                              ),
                            ),
                          if (d.allGroupMatchesCompleted && !d.hasKnockoutMatches)
                            Padding(
                              padding: const EdgeInsetsDirectional.symmetric(vertical: 8),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(minHeight: 48),
                                child: FilledButton(
                                  onPressed: () async {
                                    try {
                                      await ref.read(tournamentsProvider.notifier).advanceToKnockoutStage(d.tournament.id);
                                    } on Exception catch (e) {
                                      if (context.mounted) ref.read(toastProvider.notifier).error('$e');
                                    }
                                  },
                                  child: const Text('تصعيد للإقصائيات'),
                                ),
                              ),
                            ),
                          if (d.matches.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 12),
                            Text('المباريات (${d.matches.length})', style: Theme.of(context).textTheme.titleSmall),
                            for (final TournamentMatchRow m in d.matches.where((m) => !m.isBye))
                              Card(
                                child: ListTile(
                                  minTileHeight: 54,
                                  title: Text(
                                    '${d.playersById[m.playerAId]?.nickname ?? '...'}  \u2066${m.scoreA ?? '–'} : ${m.scoreB ?? '–'}\u2069  ${d.playersById[m.playerBId]?.nickname ?? '...'}',
                                  ),
                                  subtitle: m.refereeName.isNotEmpty ? Text('حكم: ${m.refereeName}') : null,
                                  trailing: (m.playerAId != null && m.playerBId != null)
                                      ? AppIcons.build(
                                          AppIcons.edit,
                                          size: 18,
                                          color: t.textSecondary,
                                          semanticLabel: 'تسجيل أو تعديل النتيجة',
                                        )
                                      : null,
                                  onTap: (m.playerAId != null && m.playerBId != null)
                                      ? () => unawaited(showMobileRecordMatchSheet(context, ref, d, m))
                                      : null,
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
