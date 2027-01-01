import 'dart:io';

import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/printing/document_print_service.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/settings/branch_scope_controller.dart';
import 'package:classico_pro/core/settings/reports_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/common/desktop_data_grid.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class DesktopReportsTab extends ConsumerStatefulWidget {
  const DesktopReportsTab({super.key});

  @override
  ConsumerState<DesktopReportsTab> createState() => _DesktopReportsTabState();
}

class _DesktopReportsTabState extends ConsumerState<DesktopReportsTab> {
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            SizedBox(
              width: 210,
              child: TextField(
                decoration: const InputDecoration(
                  hintText: 'بحث في البيان...',
                  isDense: true,
                  prefixIcon: Icon(AppIcons.search, size: 18),
                ),
                onChanged: (String v) => ref
                    .read(reportsProvider.notifier)
                    .applyFilter(state.filter.copyWith(search: v)),
              ),
            ),
            SizedBox(
              width: 145,
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: state.filter.section,
                decoration: const InputDecoration(labelText: 'القسم', isDense: true),
                items: const <DropdownMenuItem<String>>[
                  DropdownMenuItem(value: 'all', child: Text('الكل')),
                  DropdownMenuItem(value: 'devices', child: Text('أجهزة')),
                  DropdownMenuItem(value: 'lounge', child: Text('صالة')),
                  DropdownMenuItem(value: 'credit', child: Text('مديونية')),
                  DropdownMenuItem(value: 'expenses', child: Text('مصروفات')),
                  DropdownMenuItem(value: 'salaries', child: Text('موظف')),
                ],
                onChanged: (String? v) => ref
                    .read(reportsProvider.notifier)
                    .applyFilter(state.filter.copyWith(section: v ?? 'all')),
              ),
            ),
            SizedBox(
              width: 145,
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: state.pricingOptions.contains(state.filter.pricingGroup)
                    ? state.filter.pricingGroup
                    : 'all',
                decoration: const InputDecoration(labelText: 'التحديد', isDense: true),
                items: <DropdownMenuItem<String>>[
                  const DropdownMenuItem(value: 'all', child: Text('الكل')),
                  for (final String opt in state.pricingOptions)
                    DropdownMenuItem(value: opt, child: Text(opt)),
                ],
                onChanged: (String? v) => ref
                    .read(reportsProvider.notifier)
                    .applyFilter(state.filter.copyWith(pricingGroup: v ?? 'all')),
              ),
            ),
            SizedBox(
              width: 145,
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: state.filter.staffUserId ?? '__all__',
                decoration: const InputDecoration(labelText: 'المسؤول', isDense: true),
                items: <DropdownMenuItem<String>>[
                  const DropdownMenuItem(value: '__all__', child: Text('الكل')),
                  for (final s in state.staffOptions)
                    DropdownMenuItem(value: s.id, child: Text(s.label)),
                ],
                onChanged: (String? v) => ref
                    .read(reportsProvider.notifier)
                    .applyFilter(
                      state.filter.copyWith(
                        staffUserId: v == '__all__' ? null : v,
                        clearStaff: v == '__all__',
                      ),
                    ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: _pickDateRange,
              icon: AppIcons.build(AppIcons.calendar, size: 15),
              label: const Text('تحديد الفترة'),
            ),
            OutlinedButton(
              onPressed: () => ref.read(reportsProvider.notifier).resetAll(),
              child: const Text('الكل'),
            ),
            FilledButton.icon(
              onPressed: res == null ? null : () => _openExportDialog(res),
              icon: AppIcons.build(
                AppIcons.exportData,
                size: 16,
                color: tokens.onAccent,
              ),
              label: const Text('تصدير الكشف'),
            ),
            if (res != null)
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  '${res.elapsedMs} ms',
                  style: AppTypography.tabular(
                    TextStyle(fontSize: 12, color: tokens.textMuted),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (res != null)
          Row(
            children: <Widget>[
              _ReportKpi('أرباح الأجهزة', res.psRevenuePiasters, tokens.isDark ? tokens.accent : tokens.accentStrong, tokens.accentSoft),
              const SizedBox(width: 8),
              _ReportKpi('أرباح الصالة', res.loungeRevenuePiasters, tokens.info, tokens.infoSoft),
              const SizedBox(width: 8),
              _ReportKpi('مديونية محصلة', res.creditCollectedPiasters, tokens.purple, tokens.purpleSoft),
              const SizedBox(width: 8),
              _ReportKpi('إجمالي المصاريف', res.expensesPiasters, tokens.danger, tokens.dangerSoft),
              const SizedBox(width: 8),
              _ReportKpi('رواتب ومسحوبات', res.salariesPiasters, tokens.warning, tokens.warningSoft),
              const SizedBox(width: 8),
              _ReportKpi('صافي الربح', res.netProfitPiasters, tokens.success, tokens.successSoft),
            ],
          ),
        if (res != null) ...<Widget>[
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              _ReportKpi('نقدي (الدرج)', res.cashNetPiasters, tokens.isDark ? tokens.accent : tokens.accentStrong, tokens.surfaceElevated),
              const SizedBox(width: 8),
              _ReportKpi('إنستاباي', res.instapayNetPiasters, tokens.info, tokens.surfaceElevated),
              const SizedBox(width: 8),
              _ReportKpi('محفظة كاش', res.walletNetPiasters, tokens.purple, tokens.surfaceElevated),
              const SizedBox(width: 8),
              _ReportKpi('آجل مسجّل', res.creditIssuedPiasters, tokens.danger, tokens.surfaceElevated),
              const SizedBox(width: 8),
              _ReportKpi('إجمالي المحصّل', res.totalLiquidNetPiasters, tokens.success, tokens.successSoft),
            ],
          ),
        ],
        const SizedBox(height: 10),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tokens.borderSubtle),
            ),
            child: state.isLoading || res == null
                ? const Center(child: CircularProgressIndicator())
                : DesktopDataGrid(
                    minWidth: 840,
                    columns: const <DesktopGridColumn>[
                      DesktopGridColumn(label: 'التاريخ', fixedWidth: 130),
                      DesktopGridColumn(label: 'القسم', fixedWidth: 80),
                      DesktopGridColumn(label: 'البيان', flex: 2),
                      DesktopGridColumn(label: 'المسؤول', fixedWidth: 110),
                      DesktopGridColumn(label: 'الفرع', fixedWidth: 90),
                      DesktopGridColumn(label: 'المبلغ', fixedWidth: 105, alignment: AlignmentDirectional.centerEnd),
                      DesktopGridColumn(label: 'الرصيد التراكمي', fixedWidth: 120, alignment: AlignmentDirectional.centerEnd),
                    ],
                    rows: res.statementRows
                        .map(
                          (ReportStatementRowVm r) => DesktopGridRow(
                            cells: <Widget>[
                              Directionality(
                                textDirection: TextDirection.ltr,
                                child: Text(
                                  '${r.occurredAtUtc.toLocal().year}-${r.occurredAtUtc.toLocal().month.toString().padLeft(2, '0')}-${r.occurredAtUtc.toLocal().day.toString().padLeft(2, '0')}',
                                  style: AppTypography.tabular(const TextStyle(fontSize: 12)),
                                ),
                              ),
                              Text(r.sectionLabel),
                              Text(r.description, maxLines: 1, overflow: TextOverflow.ellipsis),
                              Text(r.actorName, maxLines: 1, overflow: TextOverflow.ellipsis),
                              Text(r.branchName, maxLines: 1, overflow: TextOverflow.ellipsis),
                              Directionality(
                                textDirection: TextDirection.ltr,
                                child: Text(
                                  Money.fromPiasters(r.signedAmountPiasters).formatEgp(),
                                  style: AppTypography.tabular(
                                    TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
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
                                  style: AppTypography.tabular(
                                    const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                        .toList(growable: false),
                  ),
          ),
        ),
      ],
    );
  }

  Future<void> _pickDateRange() async {
    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked == null) return;
    await ref.read(reportsProvider.notifier).applyFilter(
      ref.read(reportsProvider).filter.copyWith(
        fromUtc: picked.start.toUtc(),
        toUtc: picked.end.add(const Duration(days: 1)).toUtc(),
      ),
    );
  }

  Future<void> _openExportDialog(ReportSummaryResult res) async {
    final ReportsService svc = ReportsService(ref.read(appDatabaseProvider));
    final String biz =
        ref.read(activeStaffSessionProvider)?.businessName ?? 'Classico Pro';
    final printSvc = ref.read(documentPrintServiceProvider);

    await showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('تصدير كشف الحساب'),
        content: const Text('اختر صيغة التصدير المناسبة:'),
        actions: <Widget>[
          TextButton.icon(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await printSvc.printReportPdf(
                svc.toPdfDocument(businessName: biz, result: res),
                'classico_report.pdf',
              );
            },
            icon: AppIcons.build(AppIcons.filePdf, size: 18),
            label: const Text('تصدير PDF (أبيض/أسود)'),
          ),
          FilledButton.icon(
            onPressed: () async {
              Navigator.of(ctx).pop();
              final bytes = await printSvc.buildReportExcel(
                svc.toExcelPayload(businessName: biz, result: res),
              );
              final Directory dir = await getTemporaryDirectory();
              final File file = File(
                p.join(dir.path, 'classico_exports', 'report_${DateTime.now().millisecondsSinceEpoch}.xlsx'),
              );
              await file.parent.create(recursive: true);
              await file.writeAsBytes(bytes, flush: true);
              await OpenFilex.open(file.path);
              if (mounted) {
                ref.read(toastProvider.notifier).success('تم تصدير ملف Excel بنجاح.');
              }
            },
            icon: AppIcons.build(AppIcons.fileXls, size: 18),
            label: const Text('تصدير Excel (.xlsx)'),
          ),
        ],
      ),
    );
  }
}

class _ReportKpi extends StatelessWidget {
  const _ReportKpi(this.label, this.piasters, this.color, this.bg);

  final String label;
  final int piasters;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) => Expanded(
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
