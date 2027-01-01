import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/printing/document_print_service.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/settings/branch_scope_controller.dart';
import 'package:classico_pro/core/settings/journal_shift_controller.dart';
import 'package:classico_pro/core/settings/reports_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MobileJournalTab extends ConsumerStatefulWidget {
  const MobileJournalTab({super.key});

  @override
  ConsumerState<MobileJournalTab> createState() => _MobileJournalTabState();
}

class _MobileJournalTabState extends ConsumerState<MobileJournalTab> {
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

    return ListView(
      padding: const EdgeInsetsDirectional.all(14),
      children: <Widget>[
        if (state.hasOpenActivity)
          Container(
            margin: const EdgeInsetsDirectional.only(bottom: 10),
            padding: const EdgeInsetsDirectional.all(10),
            decoration: BoxDecoration(
              color: tokens.warningSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'يوجد ${state.runningDevicesCount} أجهزة و ${state.openLoungeCount} فواتير صالة مفتوحة.',
              style: TextStyle(color: tokens.warning, fontWeight: FontWeight.w700),
            ),
          ),
        _RowKpi('أجهزة', state.psRevenuePiasters, tokens.isDark ? tokens.accent : tokens.accentStrong, tokens.accentSoft),
        const SizedBox(height: 6),
        _RowKpi('صالة', state.loungeRevenuePiasters, tokens.info, tokens.infoSoft),
        const SizedBox(height: 6),
        _RowKpi('مديونية محصلة', state.creditCollectedPiasters, tokens.purple, tokens.purpleSoft),
        const SizedBox(height: 6),
        _RowKpi('مصروفات', state.expensesPiasters, tokens.danger, tokens.dangerSoft),
        const SizedBox(height: 6),
        _RowKpi('رواتب', state.salariesPiasters, tokens.warning, tokens.warningSoft),
        const SizedBox(height: 6),
        _RowKpi('الصافي المتوقع', state.netPiasters, tokens.success, tokens.successSoft),
        const SizedBox(height: 10),
        _RowKpi('نقدي (الدرج)', state.expectedCashPiasters, tokens.isDark ? tokens.accent : tokens.accentStrong, tokens.surfaceElevated),
        const SizedBox(height: 6),
        _RowKpi('إنستاباي', state.instapayNetPiasters, tokens.info, tokens.surfaceElevated),
        const SizedBox(height: 6),
        _RowKpi('محفظة كاش', state.walletNetPiasters, tokens.purple, tokens.surfaceElevated),
        const SizedBox(height: 6),
        _RowKpi('إجمالي المحصّل (كل الطرق)', state.totalLiquidNetPiasters, tokens.success, tokens.successSoft),
        const SizedBox(height: 12),
        SizedBox(
          height: 48,
          child: FilledButton.icon(
            onPressed: readOnly ? null : () => _closeShiftSheet(state),
            icon: AppIcons.build(AppIcons.notebook, size: 18, color: tokens.onAccent),
            label: const Text('تقفيل الوردية (Z-Report)'),
          ),
        ),
        const SizedBox(height: 12),
        for (final JournalDetailRowVm r in state.rows.take(40))
          Card(
            margin: const EdgeInsetsDirectional.only(bottom: 6),
            child: ListTile(
              title: Text(r.kindLabel, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${r.memo} · ${r.actorName}', maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  Money.fromPiasters(r.entryAmountPiasters).formatEgp(),
                  style: AppTypography.tabular(
                    TextStyle(
                      fontWeight: FontWeight.w800,
                      color: r.isInflow ? tokens.success : tokens.danger,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _closeShiftSheet(ShiftJournalState state) async {
    final TextEditingController ctrl = TextEditingController(
      text: (state.expectedCashPiasters / 100).toStringAsFixed(2),
    );
    final bool? ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (BuildContext ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            16,
            16,
            16,
            16 + MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text('تقفيل الوردية (Z-Report)', style: Theme.of(ctx).textTheme.titleLarge),
              const SizedBox(height: 8),
              _RowKpi('نقدي (الدرج)', state.expectedCashPiasters, AppTokens.of(ctx).info, AppTokens.of(ctx).infoSoft),
              const SizedBox(height: 6),
              _RowKpi('إنستاباي', state.instapayNetPiasters, AppTokens.of(ctx).info, AppTokens.of(ctx).surfaceElevated),
              const SizedBox(height: 6),
              _RowKpi('محفظة كاش', state.walletNetPiasters, AppTokens.of(ctx).purple, AppTokens.of(ctx).surfaceElevated),
              const SizedBox(height: 6),
              _RowKpi('إجمالي المحصّل (كل الطرق)', state.totalLiquidNetPiasters, AppTokens.of(ctx).success, AppTokens.of(ctx).successSoft),
              const SizedBox(height: 10),
              TextField(
                controller: ctrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'الجرد الفعلي للدرج (ج.م)',
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(true),
                  child: const Text('تأكيد التقفيل'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok == true) {
      int counted = state.expectedCashPiasters;
      try {
        counted = Money.parseEgp(ctrl.text.trim()).piasters;
      } on Exception {
        if (mounted) ref.read(toastProvider.notifier).error('قيمة غير صالحة.');
        ctrl.dispose();
        return;
      }
      final res = await ref
          .read(journalShiftProvider.notifier)
          .closeShift(countedCashPiasters: counted);
      if (mounted) {
        if (res.error != null) {
          ref.read(toastProvider.notifier).error(res.error!);
        } else {
          ref.read(toastProvider.notifier).success('تم تقفيل الوردية.');
        }
      }
    }
    ctrl.dispose();
  }
}

class MobileReportsTab extends ConsumerStatefulWidget {
  const MobileReportsTab({super.key});

  @override
  ConsumerState<MobileReportsTab> createState() => _MobileReportsTabState();
}

class _MobileReportsTabState extends ConsumerState<MobileReportsTab> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(
      () => ref
          .read(reportsProvider.notifier)
          .hydrate(branchId: ref.read(branchScopeProvider).effectiveBranchId),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final ReportsState state = ref.watch(reportsProvider);
    final ReportSummaryResult? res = state.result;

    return ListView(
      padding: const EdgeInsetsDirectional.all(14),
      children: <Widget>[
        TextField(
          decoration: const InputDecoration(
            hintText: 'بحث في البيان...',
            isDense: true,
            prefixIcon: Icon(AppIcons.search, size: 18),
          ),
          onChanged: (String v) => ref
              .read(reportsProvider.notifier)
              .applyFilter(state.filter.copyWith(search: v)),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: const <(String, String)>[
              ('all', 'الكل'),
              ('devices', 'أجهزة'),
              ('lounge', 'صالة'),
              ('credit', 'مديونية'),
              ('expenses', 'مصروفات'),
              ('salaries', 'رواتب'),
            ].map(((String, String) e) {
              final bool selected = state.filter.section == e.$1;
              return Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: ChoiceChip(
                  label: Text(e.$2),
                  selected: selected,
                  selectedColor: tokens.accentSoft,
                  onSelected: (_) => ref
                      .read(reportsProvider.notifier)
                      .applyFilter(state.filter.copyWith(section: e.$1)),
                ),
              );
            }).toList(growable: false),
          ),
        ),
        const SizedBox(height: 10),
        if (res == null)
          const Center(child: CircularProgressIndicator())
        else ...<Widget>[
          _RowKpi('أرباح الأجهزة', res.psRevenuePiasters, tokens.isDark ? tokens.accent : tokens.accentStrong, tokens.accentSoft),
          const SizedBox(height: 6),
          _RowKpi('أرباح الصالة', res.loungeRevenuePiasters, tokens.info, tokens.infoSoft),
          const SizedBox(height: 6),
          _RowKpi('مديونية محصلة', res.creditCollectedPiasters, tokens.purple, tokens.purpleSoft),
          const SizedBox(height: 6),
          _RowKpi('إجمالي المصاريف', res.expensesPiasters, tokens.danger, tokens.dangerSoft),
          const SizedBox(height: 6),
          _RowKpi('رواتب ومسحوبات', res.salariesPiasters, tokens.warning, tokens.warningSoft),
          const SizedBox(height: 6),
          _RowKpi('صافي الربح', res.netProfitPiasters, tokens.success, tokens.successSoft),
          const SizedBox(height: 10),
          _RowKpi('نقدي (الدرج)', res.cashNetPiasters, tokens.isDark ? tokens.accent : tokens.accentStrong, tokens.surfaceElevated),
          const SizedBox(height: 6),
          _RowKpi('إنستاباي', res.instapayNetPiasters, tokens.info, tokens.surfaceElevated),
          const SizedBox(height: 6),
          _RowKpi('محفظة كاش', res.walletNetPiasters, tokens.purple, tokens.surfaceElevated),
          const SizedBox(height: 6),
          _RowKpi('آجل مسجّل', res.creditIssuedPiasters, tokens.danger, tokens.surfaceElevated),
          const SizedBox(height: 6),
          _RowKpi('إجمالي المحصّل (كل الطرق)', res.totalLiquidNetPiasters, tokens.success, tokens.successSoft),
          const SizedBox(height: 12),
          SizedBox(
            height: 48,
            child: FilledButton.icon(
              onPressed: () async {
                final svc = ReportsService(ref.read(appDatabaseProvider));
                final biz =
                    ref.read(activeStaffSessionProvider)?.businessName ??
                    'Classico Pro';
                await ref.read(documentPrintServiceProvider).printReportPdf(
                  svc.toPdfDocument(businessName: biz, result: res),
                  'classico_report.pdf',
                );
              },
              icon: AppIcons.build(AppIcons.filePdf, size: 18, color: tokens.onAccent),
              label: const Text('طباعة / تصدير PDF (أبيض/أسود)'),
            ),
          ),
          const SizedBox(height: 12),
          for (final ReportStatementRowVm r in res.statementRows.take(50))
            Card(
              margin: const EdgeInsetsDirectional.only(bottom: 6),
              child: ListTile(
                title: Text(r.sectionLabel, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${r.description} · ${r.actorName}', maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        Money.fromPiasters(r.signedAmountPiasters).formatEgp(),
                        style: AppTypography.tabular(
                          TextStyle(
                            fontWeight: FontWeight.w800,
                            color: r.signedAmountPiasters >= 0
                                ? tokens.success
                                : tokens.danger,
                          ),
                        ),
                      ),
                    ),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        Money.fromPiasters(r.runningBalancePiasters).formatEgp(),
                        style: TextStyle(fontSize: 12, color: tokens.textMuted),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _RowKpi extends StatelessWidget {
  const _RowKpi(this.label, this.piasters, this.color, this.bg);

  final String label;
  final int piasters;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsetsDirectional.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: color, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(width: 8),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Text(
            Money.fromPiasters(piasters).formatEgp(),
            style: AppTypography.tabular(
              TextStyle(color: color, fontWeight: FontWeight.w800),
            ),
          ),
        ),
      ],
    ),
  );
}
