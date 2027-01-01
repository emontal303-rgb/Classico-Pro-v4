import 'dart:async';

import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/icons/brand_assets.dart';
import 'package:classico_pro/core/security/access_control_service.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/tournaments/tournament_controller.dart';
import 'package:classico_pro/core/tournaments/tournament_models.dart';
import 'package:classico_pro/core/ui_services/queued_dialog_service.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/tournaments/desktop_tournament_approve_dialog.dart';
import 'package:classico_pro/presentation/desktop/tournaments/desktop_tournament_bracket_view.dart';
import 'package:classico_pro/presentation/desktop/tournaments/desktop_tournament_crowning_dialog.dart';
import 'package:classico_pro/presentation/desktop/tournaments/desktop_tournament_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Full-screen Desktop Tournaments Command Center overlay launched from the
/// gold `البطولات` button in Gaming Rooms.
class DesktopTournamentsDialog extends ConsumerStatefulWidget {
  const DesktopTournamentsDialog({super.key});

  @override
  ConsumerState<DesktopTournamentsDialog> createState() =>
      _DesktopTournamentsDialogState();
}

class _DesktopTournamentsDialogState
    extends ConsumerState<DesktopTournamentsDialog> {
  String _playerSearch = '';

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() => ref.read(tournamentsProvider.notifier).refresh());
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens t = AppTokens.of(context);
    final TournamentsState st = ref.watch(tournamentsProvider);
    final TournamentDetailVm? detail = st.selectedDetail;

    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      backgroundColor: t.canvas,
      child: Column(
        children: <Widget>[
          // Header
          Container(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: t.surfaceHeader,
              border: Border(bottom: BorderSide(color: t.borderSubtle)),
            ),
            child: Row(
              children: <Widget>[
                AppIcons.build(AppIcons.trophy, size: 24, color: t.warning),
                const SizedBox(width: 8),
                Text('إدارة البطولات', style: Theme.of(context).textTheme.titleLarge),
                const Spacer(),
                FilledButton.icon(
                  onPressed: () => unawaited(showDesktopCreateTournamentDialog(context, ref)),
                  icon: AppIcons.build(AppIcons.add, size: 16, color: t.onAccent),
                  label: const Text('بطولة جديدة'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () => _showAccountsModal(st),
                  icon: AppIcons.build(AppIcons.wallet, size: 16),
                  label: const Text('حسابات البطولات'),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'إغلاق',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: AppIcons.build(AppIcons.close, size: 20),
                ),
              ],
            ),
          ),
          // Body split: tournaments list (start) | detail workspace (end)
          Expanded(
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 260,
                  child: Container(
                    decoration: BoxDecoration(
                      color: t.surface,
                      border: BorderDirectional(end: BorderSide(color: t.borderSubtle)),
                    ),
                    child: st.tournaments.isEmpty
                        ? Center(
                            child: Text(
                              'لا توجد بطولات بعد.',
                              style: TextStyle(color: t.textSecondary),
                            ),
                          )
                        : ListView.builder(
                            itemCount: st.tournaments.length,
                            itemBuilder: (BuildContext _, int i) {
                              final TournamentRow r = st.tournaments[i];
                              final bool sel = r.id == st.selectedId;
                              return ListTile(
                                selected: sel,
                                selectedTileColor: t.accentSoft,
                                title: Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                                subtitle: Text(
                                  '${TournamentMode.fromDb(r.mode).labelAr} · ${TournamentStatus.fromDb(r.status).labelAr}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                onTap: () => ref.read(tournamentsProvider.notifier).selectTournament(r.id),
                              );
                            },
                          ),
                  ),
                ),
                Expanded(
                  child: detail == null
                      ? Center(
                          child: Text(
                            'أنشئ بطولة أو اختر بطولة لعرض اللاعبين والمباريات.',
                            style: TextStyle(color: t.textSecondary),
                          ),
                        )
                      : _buildDetailWorkspace(t, st, detail),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _guard(Future<void> Function() action) async {
    try { await action(); } on Exception catch (e) { if (mounted) ref.read(toastProvider.notifier).error('$e'); }
  }

  Widget _buildDetailWorkspace(AppTokens t, TournamentsState st, TournamentDetailVm d) {
    final AccessControlService acs = ref.watch(accessControlProvider);
    final bool isAdmin = ref.watch(activeStaffSessionProvider)?.isAdmin ?? false;
    final bool canEditOps = acs.canEdit('monitoring');
    final bool canArchive = acs.canEdit('archive_tournaments');
    final String publicUrl = st.publicRegistrationUrl(d.tournament.publicSlug);
    return DefaultTabController(
      length: 2,
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsetsDirectional.all(12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text(d.tournament.title, style: Theme.of(context).textTheme.titleMedium),
                Chip(label: Text(TournamentStatus.fromDb(d.tournament.status).labelAr)),
                Chip(
                  label: Text(
                    'المحصّل: ${Money.fromPiasters(d.summary.netRevenuePiasters).formatEgp()}',
                  ),
                ),
                Chip(
                  label: Text(
                    'المتبقي (المعتمدون فقط): ${Money.fromPiasters(d.summary.remainingReceivablePiasters).formatEgp()}',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => unawaited(
                    showDialog<void>(
                      context: context,
                      builder: (_) => DesktopTournamentQrDialog(
                        title: d.tournament.title,
                        url: publicUrl,
                      ),
                    ),
                  ),
                  icon: AppIcons.build(AppIcons.share, size: 16),
                  label: const Text('رابط QR'),
                ),
                OutlinedButton.icon(
                  onPressed: () => unawaited(
                    showDialog<void>(
                      context: context,
                      builder: (_) => DesktopTournamentCrowningDialog(detail: d),
                    ),
                  ),
                  icon: AppIcons.build(AppIcons.trophy, size: 16, color: t.warning),
                  label: const Text('التتويج / PDF'),
                ),
                if (d.status == TournamentStatus.registration && canEditOps)
                  FilledButton.icon(
                    onPressed: () => unawaited(_guard(() => ref.read(tournamentsProvider.notifier).startTournament(d.tournament.id))),
                    icon: AppIcons.build(AppIcons.play, size: 16, color: t.onAccent),
                    label: const Text('بدء البطولة'),
                  ),
                if ((d.status == TournamentStatus.running || d.status == TournamentStatus.knockout) && isAdmin)
                  OutlinedButton(
                    onPressed: () => unawaited(_guard(() => ref.read(tournamentsProvider.notifier).forceComplete(d.tournament.id))),
                    child: const Text('إنهاء إجباري'),
                  ),
                if (!d.tournament.isArchived && canArchive)
                  OutlinedButton(
                    onPressed: () => unawaited(_guard(() => ref.read(tournamentsProvider.notifier).archiveTournament(d.tournament.id))),
                    child: const Text('أرشفة'),
                  ),
                if (isAdmin)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: t.danger,
                      side: BorderSide(color: t.danger.withValues(alpha: 0.5)),
                    ),
                    onPressed: () async {
                      final bool ok = await ref.read(queuedDialogProvider.notifier).showConfirm(
                        title: 'حذف البطولة',
                        message: 'سيتم حذف بطولة «${d.tournament.title}» ورد جميع المدفوعات لحساباتها الأصلية بقيد عكسي.',
                        tone: DialogTone.danger,
                        confirmLabel: 'حذف البطولة',
                      );
                      if (!ok || !mounted) return;
                      await _guard(() => ref.read(tournamentsProvider.notifier).deleteTournament(d.tournament.id));
                      if (mounted) ref.read(toastProvider.notifier).success('تم حذف البطولة ورد المدفوعات بنجاح.');
                    },
                    icon: AppIcons.build(AppIcons.delete, size: 16, color: t.danger),
                    label: const Text('حذف البطولة'),
                  ),
              ],
            ),
          ),
          const TabBar(
            tabs: <Tab>[
              Tab(text: 'اللاعبون والموافقات'),
              Tab(text: 'المباريات والترتيب والشجرة'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: <Widget>[
                _buildPlayersTab(t, d),
                DesktopTournamentBracketView(
                  detail: d,
                  onRecordMatch: (TournamentMatchRow m) =>
                      unawaited(showDesktopRecordScoreDialog(context, ref, d, m)),
                  onAdvanceToKnockout: () async {
                    try {
                      await ref.read(tournamentsProvider.notifier).advanceToKnockoutStage(d.tournament.id);
                    } on Exception catch (e) {
                      if (mounted) ref.read(toastProvider.notifier).error('$e');
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPlayersTab(AppTokens t, TournamentDetailVm d) {
    final String q = _playerSearch.trim().toLowerCase();
    final bool canEditOps = ref.watch(accessControlProvider).canEdit('monitoring');
    final bool canRemoveApproved = canEditOps && d.status == TournamentStatus.registration;
    final List<TournamentPlayerRow> visible = d.players
        .where(
          (TournamentPlayerRow p) =>
              p.deletedAt == null &&
              p.approvalStatus != 'rejected' &&
              (q.isEmpty ||
                  p.nickname.toLowerCase().contains(q) ||
                  p.fullName.toLowerCase().contains(q)),
        )
        .toList(growable: false);

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsetsDirectional.all(10),
          child: Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(hintText: 'بحث عن لاعب...'),
                  onChanged: (String v) => setState(() => _playerSearch = v),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () => unawaited(showDesktopAddPlayerDialog(context, ref, d)),
                icon: AppIcons.build(AppIcons.userPlus, size: 16, color: t.onAccent),
                label: const Text('إضافة لاعب'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: visible.length,
            itemBuilder: (BuildContext _, int i) {
              final TournamentPlayerRow p = visible[i];
              final bool isPending = p.approvalStatus == 'pending';
              final int rem = (d.tournament.entryFeePiasters - p.paidPiasters)
                  .clamp(0, d.tournament.entryFeePiasters);
              return ListTile(
                leading: BrandAssets.svgAsset(BrandAssets.curatedLogoPath(p.logoId), size: 30),
                title: Text('${p.nickname} (${p.fullName})'),
                subtitle: Text(
                  isPending
                      ? 'بانتظار الموافقة · ${p.paymentStatus}'
                      : 'مدفوع: ${Money.fromPiasters(p.paidPiasters).formatEgp()} · المتبقي: ${Money.fromPiasters(rem).formatEgp()}',
                ),
                trailing: Wrap(
                  spacing: 6,
                  children: <Widget>[
                    if (isPending && canEditOps) ...<Widget>[
                      FilledButton(
                        onPressed: () => unawaited(showDesktopApprovePlayerDialog(context, ref, d, p)),
                        child: const Text('قبول وتأكيد'),
                      ),
                      OutlinedButton(
                        onPressed: () => unawaited(_guard(() => ref.read(tournamentsProvider.notifier).rejectPendingPlayer(tournamentId: d.tournament.id, playerId: p.id))),
                        child: const Text('رفض'),
                      ),
                    ] else if (rem > 0 && canEditOps)
                      OutlinedButton(
                        onPressed: () => unawaited(_guard(() => ref.read(tournamentsProvider.notifier).collectRemainingPayment(tournamentId: d.tournament.id, playerId: p.id, amountPiasters: rem))),
                        child: const Text('تحصيل المتبقي'),
                      ),
                    if (isPending ? canEditOps : canRemoveApproved)
                      IconButton(
                        tooltip: 'إزالة اللاعب',
                        onPressed: () => unawaited(_guard(() => ref.read(tournamentsProvider.notifier).rejectPendingPlayer(tournamentId: d.tournament.id, playerId: p.id))),
                        icon: AppIcons.build(AppIcons.delete, size: 16, color: t.danger),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  void _showAccountsModal(TournamentsState st) {
    int totalNet = 0;
    int unswept = 0;
    for (final TournamentPaymentRow p in st.allPayments) {
      totalNet += p.amountPiasters;
      if (!p.isArchivedSweep) unswept += p.amountPiasters;
    }
    unawaited(
      showDialog<void>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          title: const Text('حسابات جميع البطولات'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text('صافي إيرادات كل البطولات: ${Money.fromPiasters(totalNet).formatEgp()}'),
                const SizedBox(height: 6),
                Text('غير مورّد للأرشيف: ${Money.fromPiasters(unswept).formatEgp()}'),
                const SizedBox(height: 12),
                Text('آخر الحركات: ${st.allPayments.length} حركة'),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('إغلاق')),
            if (unswept != 0 && ref.read(accessControlProvider).canEdit('archive_tournaments'))
              FilledButton(
                onPressed: () async {
                  await _guard(() => ref.read(tournamentsProvider.notifier).sweepUnsweptAccounts());
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
                child: const Text('توريد وأرشفة المدفوعات'),
              ),
          ],
        ),
      ),
    );
  }
}
