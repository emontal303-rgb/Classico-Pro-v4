import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/settings/branch_scope_controller.dart';
import 'package:classico_pro/core/settings/journal_shift_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/common/desktop_data_grid.dart';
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
                    : 'بداية الوردية: ${started.year}-${started.month.toString().padLeft(2, '0')}-${started.day.toString().padLeft(2, '0')} ${started.hour.toString().padLeft(2, '0')}:${started.minute.toString().padLeft(2, '0')}',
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
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            _ShiftKpi('أجهزة', state.psRevenuePiasters, tokens.isDark ? tokens.accent : tokens.accentStrong, tokens.accentSoft),
            _ShiftKpi('صالة', state.loungeRevenuePiasters, tokens.info, tokens.infoSoft),
            _ShiftKpi('مديونية محصلة', state.creditCollectedPiasters, tokens.purple, tokens.purpleSoft),
            _ShiftKpi('مصروفات', state.expensesPiasters, tokens.danger, tokens.dangerSoft),
            _ShiftKpi('رواتب', state.salariesPiasters, tokens.warning, tokens.warningSoft),
            _ShiftKpi('الصافي المتوقع', state.netPiasters, tokens.success, tokens.successSoft),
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
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    '${r.postedAtUtc.toLocal().hour.toString().padLeft(2, '0')}:${r.postedAtUtc.toLocal().minute.toString().padLeft(2, '0')}',
                    style: AppTypography.tabular(const TextStyle(fontSize: 12)),
                  ),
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

  Future<void> _openFullJournalModal(ShiftJournalState state) async {
    final AppTokens tokens = AppTokens.of(context);
    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => Dialog(
        child: SizedBox(
          width: 900,
          height: 560,
          child: Padding(
            padding: const EdgeInsetsDirectional.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Text(
                      'كشف اليومية التفصيلي',
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'إغلاق',
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(AppIcons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Expanded(child: _buildJournalGrid(state, tokens)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openCloseShiftModal(ShiftJournalState state) async {
    final TextEditingController countedCtrl = TextEditingController(
      text: (state.expectedCashPiasters / 100).toStringAsFixed(2),
    );
    final TextEditingController notesCtrl = TextEditingController();
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('ملخص تقفيل الوردية (Z-Report)'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (state.hasOpenActivity)
                Padding(
                  padding: const EdgeInsetsDirectional.only(bottom: 10),
                  child: Text(
                    'تحذير: لا يزال هناك ${state.runningDevicesCount} أجهزة و ${state.openLoungeCount} فواتير صالة مفتوحة!',
                    style: TextStyle(
                      color: AppTokens.of(ctx).warning,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              _ModalRow('إجمالي الداخل', state.totalInPiasters),
              _ModalRow('إجمالي الخارج', state.totalOutPiasters),
              _ModalRow('الصافي المتبقي', state.netPiasters),
              _ModalRow('النقد المتوقع بالدرج', state.expectedCashPiasters),
              const SizedBox(height: 12),
              TextField(
                controller: countedCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'الجرد الفعلي للدرج (ج.م)',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: notesCtrl,
                decoration: const InputDecoration(
                  labelText: 'ملاحظات التقفيل',
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('تأكيد تقفيل الوردية'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      int counted = state.expectedCashPiasters;
      try {
        counted = Money.parseEgp(countedCtrl.text.trim()).piasters;
      } on Exception {
        if (mounted) {
          ref.read(toastProvider.notifier).error('قيمة الجرد غير صالحة.');
        }
        countedCtrl.dispose();
        notesCtrl.dispose();
        return;
      }
      final res = await ref
          .read(journalShiftProvider.notifier)
          .closeShift(countedCashPiasters: counted, notes: notesCtrl.text);
      if (!mounted) return;
      if (res.error != null) {
        ref.read(toastProvider.notifier).error(res.error!);
      } else {
        ref.read(toastProvider.notifier).success(
          'تم تقفيل الوردية — فرق الجرد: ${Money.fromPiasters(res.variancePiasters).formatEgp()}',
        );
      }
    }
    countedCtrl.dispose();
    notesCtrl.dispose();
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
    return Container(
      width: 140,
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: color),
          ),
          const SizedBox(height: 2),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              Money.fromPiasters(piasters).formatEgp(),
              style: AppTypography.tabular(
                TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: color),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModalRow extends StatelessWidget {
  const _ModalRow(this.label, this.piasters);

  final String label;
  final int piasters;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Text(label),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              Money.fromPiasters(piasters).formatEgp(),
              style: AppTypography.tabular(
                const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
