import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/settings/branch_scope_controller.dart';
import 'package:classico_pro/core/settings/journal_shift_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/common/desktop_data_grid.dart';
import 'package:classico_pro/presentation/desktop/settings/desktop_shift_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class DesktopJournalTab extends ConsumerStatefulWidget {
  const DesktopJournalTab({super.key});

  @override
  ConsumerState<DesktopJournalTab> createState() => _DesktopJournalTabState();
}

class _DesktopJournalTabState extends ConsumerState<DesktopJournalTab> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(
      () => ref
          .read(journalShiftProvider.notifier)
          .refresh(branchId: ref.read(branchScopeProvider).effectiveBranchId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final ShiftJournalState state = ref.watch(journalShiftProvider);
    final bool readOnly = ref.watch(branchScopeProvider).isReadOnlyView;
    final DateTime? started = state.shiftStartUtc?.toLocal();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Container(
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: tokens.surfaceElevated,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: tokens.borderSubtle),
              ),
              child: Text(
                started == null
                    ? 'الوردية الحالية'
                    : 'بداية الوردية: ${started.year}-${started.month.toString().padLeft(2, '0')}-${started.day.toString().padLeft(2, '0')} · ${formatShiftTime12h(started)}',
                style: AppTypography.tabular(const TextStyle(fontSize: 12)),
              ),
            ),
            FilledButton.icon(
              onPressed: readOnly ? null : () => _openCloseShiftModal(state),
              icon: AppIcons.build(
                AppIcons.notebook,
                size: 16,
                color: tokens.onAccent,
              ),
              label: const Text('تقفيل اليومية (Z-Report)'),
            ),
            OutlinedButton.icon(
              onPressed: () => _openFullJournalModal(state),
              icon: AppIcons.build(AppIcons.eye, size: 16),
              label: const Text('عرض اليومية'),
            ),
          ],
        ),
        if (state.hasOpenActivity) ...<Widget>[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: tokens.warningSoft,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: tokens.warning),
            ),
            child: Row(
              children: <Widget>[
                AppIcons.build(AppIcons.warning, size: 16, color: tokens.warning),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'تنبيه: يوجد ${state.runningDevicesCount} أجهزة قيد التشغيل و ${state.openLoungeCount} فواتير صالة مفتوحة حالياً.',
                    style: TextStyle(
                      fontSize: 12,
                      color: tokens.warning,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: tokens.warning,
                    minimumSize: const Size(0, 30),
                  ),
                  onPressed: () => ref
                      .read(journalShiftProvider.notifier)
                      .refresh(branchId: ref.read(branchScopeProvider).effectiveBranchId),
                  icon: AppIcons.build(AppIcons.refresh, size: 14, color: tokens.warning),
                  label: const Text('تحديث'),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        Row(
          children: <Widget>[
            _ShiftKpi('أجهزة', state.psRevenuePiasters, tokens.isDark ? tokens.accent : tokens.accentStrong, tokens.accentSoft),
            const SizedBox(width: 8),
            _ShiftKpi('صالة', state.loungeRevenuePiasters, tokens.info, tokens.infoSoft),
            const SizedBox(width: 8),
            _ShiftKpi('مديونية محصلة', state.creditCollectedPiasters, tokens.purple, tokens.purpleSoft),
            const SizedBox(width: 8),
            _ShiftKpi('مصروفات', state.expensesPiasters, tokens.danger, tokens.dangerSoft),
            const SizedBox(width: 8),
            _ShiftKpi('رواتب', state.salariesPiasters, tokens.warning, tokens.warningSoft),
            const SizedBox(width: 8),
            _ShiftKpi('الصافي المتوقع', state.netPiasters, tokens.success, tokens.successSoft),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            _ShiftKpi('نقدي (الدرج)', state.expectedCashPiasters, tokens.isDark ? tokens.accent : tokens.accentStrong, tokens.surfaceElevated),
            const SizedBox(width: 8),
            _ShiftKpi('إنستاباي', state.instapayNetPiasters, tokens.info, tokens.surfaceElevated),
            const SizedBox(width: 8),
            _ShiftKpi('محفظة كاش', state.walletNetPiasters, tokens.purple, tokens.surfaceElevated),
            const SizedBox(width: 8),
            _ShiftKpi('آجل مسجّل', state.creditIssuedPiasters, tokens.danger, tokens.surfaceElevated),
            const SizedBox(width: 8),
            _ShiftKpi('إجمالي المحصّل', state.totalLiquidNetPiasters, tokens.success, tokens.successSoft),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tokens.borderSubtle),
            ),
            child: _buildJournalGrid(state, tokens),
          ),
        ),
      ],
    );
  }

  Widget _buildJournalGrid(ShiftJournalState state, AppTokens tokens) {
    return DesktopDataGrid(
      minWidth: 720,
      columns: const <DesktopGridColumn>[
        DesktopGridColumn(label: 'الوقت', fixedWidth: 90),
        DesktopGridColumn(label: 'القسم', fixedWidth: 120),
        DesktopGridColumn(label: 'البيان', flex: 2),
        DesktopGridColumn(label: 'الفرع', fixedWidth: 95),
        DesktopGridColumn(label: 'المسؤول', fixedWidth: 110),
        DesktopGridColumn(label: 'المبلغ', fixedWidth: 110, alignment: AlignmentDirectional.centerEnd),
      ],
      rows: state.rows
          .map(
            (JournalDetailRowVm r) => DesktopGridRow(
              cells: <Widget>[
                Text(
                  formatShiftTime12h(r.postedAtUtc),
                  style: AppTypography.tabular(const TextStyle(fontSize: 12)),
                ),
                Text(r.kindLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(r.memo, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(r.branchName, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(r.actorName, maxLines: 1, overflow: TextOverflow.ellipsis),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    Money.fromPiasters(r.entryAmountPiasters).formatEgp(),
                    style: AppTypography.tabular(
                      TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: r.isInflow ? tokens.success : tokens.danger,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          )
          .toList(growable: false),
    );
  }

  Future<void> _openFullJournalModal(ShiftJournalState state) =>
      showDesktopFullJournalDialog(context, state);

  Future<void> _openCloseShiftModal(ShiftJournalState state) async {
    final res = await showDesktopCloseShiftDialog(context, state);
    if (res == null || !mounted) return;
    final outcome = await ref
        .read(journalShiftProvider.notifier)
        .closeShift(countedCashPiasters: res.countedPiasters, notes: res.notes);
    if (!mounted) return;
    if (outcome.error != null) {
      ref.read(toastProvider.notifier).error(outcome.error!);
    } else {
      ref.read(toastProvider.notifier).success(
        'تم تقفيل الوردية — فرق الجرد: ${Money.fromPiasters(outcome.variancePiasters).formatEgp()}',
      );
    }
  }
}

class _ShiftKpi extends StatelessWidget {
  const _ShiftKpi(this.label, this.piasters, this.color, this.bg);

  final String label;
  final int piasters;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color),
            ),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  Money.fromPiasters(piasters).formatEgp(),
                  style: AppTypography.tabular(
                    TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: color),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
