import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/database/app_database.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/settings/branch_scope_controller.dart';
import 'package:classico_pro/core/settings/salaries_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/common/desktop_data_grid.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class DesktopSalariesTab extends ConsumerStatefulWidget {
  const DesktopSalariesTab({super.key});

  @override
  ConsumerState<DesktopSalariesTab> createState() => _DesktopSalariesTabState();
}

class _DesktopSalariesTabState extends ConsumerState<DesktopSalariesTab> {
  final TextEditingController _amountCtrl = TextEditingController();
  final TextEditingController _notesCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() => ref.read(salariesProvider.notifier).refresh());
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final SalariesState state = ref.watch(salariesProvider);
    final bool readOnly = ref.watch(branchScopeProvider).isReadOnlyView;
    final bool isAdmin = ref.watch(activeStaffSessionProvider)?.isAdmin ?? false;
    final EmployeeSalarySummaryVm? selected = state.selectedEmployee;

    if (selected == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              _SalaryKpiCard(
                label: 'إجمالي الرواتب الأساسية',
                piasters: state.totalBasePiasters,
                color: tokens.info,
                bg: tokens.infoSoft,
              ),
              const SizedBox(width: 10),
              _SalaryKpiCard(
                label: 'إجمالي مسحوبات الوردية',
                piasters: state.totalWithdrawalsPiasters,
                color: tokens.warning,
                bg: tokens.warningSoft,
              ),
              const SizedBox(width: 10),
              _SalaryKpiCard(
                label: 'إجمالي المتبقي صرفه',
                piasters: state.totalRemainingPiasters,
                color: tokens.success,
                bg: tokens.successSoft,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: tokens.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: tokens.borderSubtle),
              ),
              child: DesktopDataGrid(
                minWidth: 620,
                columns: const <DesktopGridColumn>[
                  DesktopGridColumn(label: 'الموظف', flex: 2),
                  DesktopGridColumn(label: 'الدورة', fixedWidth: 90),
                  DesktopGridColumn(label: 'الأساسي', fixedWidth: 120),
                  DesktopGridColumn(label: 'المسحوبات', fixedWidth: 120),
                  DesktopGridColumn(label: 'المتبقي', fixedWidth: 120),
                ],
                rows: state.employees
                    .map(
                      (EmployeeSalarySummaryVm e) => DesktopGridRow(
                        onTap: () => ref
                            .read(salariesProvider.notifier)
                            .selectEmployee(e.userId),
                        cells: <Widget>[
                          Text(
                            e.name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(e.cycle == 'weekly' ? 'أسبوعي' : 'شهري'),
                          _amt(e.baseSalaryPiasters, tokens.textPrimary),
                          _amt(e.unsettledWithdrawalsPiasters, tokens.warning),
                          _amt(
                            e.remainingPiasters,
                            e.remainingPiasters < 0
                                ? tokens.danger
                                : tokens.success,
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            TextButton.icon(
              onPressed: () =>
                  ref.read(salariesProvider.notifier).selectEmployee(null),
              icon: const Icon(Icons.arrow_back),
              label: const Text('العودة للملخص العام'),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'كشف حساب: ${selected.name}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: <Widget>[
            _SalaryKpiCard(
              label: 'الراتب الأساسي',
              piasters: selected.baseSalaryPiasters,
              color: tokens.info,
              bg: tokens.infoSoft,
            ),
            const SizedBox(width: 10),
            _SalaryKpiCard(
              label: 'المسحوبات غير المسواة',
              piasters: selected.unsettledWithdrawalsPiasters,
              color: tokens.warning,
              bg: tokens.warningSoft,
            ),
            const SizedBox(width: 10),
        _SalaryKpiCard(label: 'المتبقي للصرف', piasters: selected.remainingPiasters, color: selected.remainingPiasters < 0 ? tokens.danger : tokens.success, bg: selected.remainingPiasters < 0 ? tokens.dangerSoft : tokens.successSoft),
          ],
        ),
        const SizedBox(height: 10),
        if (!readOnly)
          Container(
            padding: const EdgeInsetsDirectional.all(10),
            decoration: BoxDecoration(
              color: tokens.surfaceElevated,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tokens.borderSubtle),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                SizedBox(
                  width: 140,
                  child: TextField(
                    controller: _amountCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'المبلغ (ج.م)',
                      isDense: true,
                    ),
                  ),
                ),
                SizedBox(
                  width: 240,
                  child: TextField(
                    controller: _notesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'بيان / ملاحظة',
                      isDense: true,
                    ),
                  ),
                ),
                FilledButton.icon(
                  onPressed: () => _submitWithdrawal(selected),
                  icon: AppIcons.build(
                    AppIcons.remove,
                    size: 16,
                    color: tokens.onAccent,
                  ),
                  label: const Text('تسجيل مسحوبات (خصم)'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _settle(selected),
                  icon: AppIcons.build(AppIcons.check, size: 16),
                  label: const Text('صرف المتبقي وتصفية الحساب'),
                ),
              ],
            ),
          ),
        const SizedBox(height: 10),
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: tokens.borderSubtle),
            ),
            child: DesktopDataGrid(
              minWidth: 640,
              columns: const <DesktopGridColumn>[
                DesktopGridColumn(label: 'التاريخ', fixedWidth: 140),
                DesktopGridColumn(label: 'النوع', fixedWidth: 110),
                DesktopGridColumn(label: 'ملاحظة', flex: 2),
                DesktopGridColumn(label: 'المبلغ', fixedWidth: 110),
                DesktopGridColumn(label: 'إلغاء', fixedWidth: 70, alignment: AlignmentDirectional.center),
              ],
              rows: selected.unsettledRecords
                  .map(
                    (SalaryRecordRow r) => DesktopGridRow(
                      cells: <Widget>[
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            '${r.occurredAt.toLocal().year}-${r.occurredAt.toLocal().month.toString().padLeft(2, '0')}-${r.occurredAt.toLocal().day.toString().padLeft(2, '0')}',
                            style: AppTypography.tabular(const TextStyle(fontSize: 12)),
                          ),
                        ),
                        Text(r.recordType == 'withdrawal' ? 'مسحوبات' : 'تصفية راتب'),
                        Text(r.notes.isEmpty ? '—' : r.notes),
                        _amt(r.amountPiasters, tokens.danger),
                        if (isAdmin && !readOnly)
                          IconButton(
                            tooltip: 'إلغاء بقيد عكسي',
                            onPressed: () async {
                              final String? err = await ref
                                  .read(salariesProvider.notifier)
                                  .voidRecord(r, 'إلغاء من شاشة المرتبات');
                              if (!mounted) return;
                              if (err != null) {
                                ref.read(toastProvider.notifier).error(err);
                              } else {
                                ref.read(toastProvider.notifier).success('تم عكس حركة الراتب.');
                              }
                            },
                            icon: AppIcons.build(
                              AppIcons.arrowCounterClockwise,
                              size: 16,
                              color: tokens.danger,
                            ),
                          )
                        else
                          const SizedBox.shrink(),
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

  Future<void> _submitWithdrawal(EmployeeSalarySummaryVm emp) async {
    int piasters = 0;
    try {
      piasters = Money.parseEgp(_amountCtrl.text.trim()).piasters;
    } on Exception {
      ref.read(toastProvider.notifier).error('أدخل مبلغاً صحيحاً.');
      return;
    }
    if (piasters > emp.remainingPiasters) {
      final bool? go = await showDialog<bool>(
        context: context,
        builder: (BuildContext ctx) => AlertDialog(
          title: const Text('تحذير: تجاوز المتبقي'),
          content: Text(
            'المبلغ أكبر من المتبقي (${Money.fromPiasters(emp.remainingPiasters).formatEgp()}). هل تريد المتابعة؟',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('متابعة'),
            ),
          ],
        ),
      );
      if (go != true) return;
    }
    final String? err = await ref
        .read(salariesProvider.notifier)
        .recordWithdrawal(
          employeeUserId: emp.userId,
          amountPiasters: piasters,
          notes: _notesCtrl.text,
        );
    if (!mounted) return;
    if (err != null) {
      ref.read(toastProvider.notifier).error(err);
    } else {
      _amountCtrl.clear();
      _notesCtrl.clear();
      ref.read(toastProvider.notifier).success('تم تسجيل المسحوبات بنجاح.');
    }
  }

  Future<void> _settle(EmployeeSalarySummaryVm emp) async {
    final String? err = await ref
        .read(salariesProvider.notifier)
        .settleRemainingSalary(employee: emp, notes: _notesCtrl.text);
    if (!mounted) return;
    if (err != null) {
      ref.read(toastProvider.notifier).error(err);
    } else {
      _notesCtrl.clear();
      ref.read(toastProvider.notifier).success('تم صرف المتبقي وتصفية الحساب.');
    }
  }

  Widget _amt(int piasters, Color color) => Directionality(
    textDirection: TextDirection.ltr,
    child: Text(
      Money.fromPiasters(piasters).formatEgp(),
      style: AppTypography.tabular(
        TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: color),
      ),
    ),
  );
}

class _SalaryKpiCard extends StatelessWidget {
  const _SalaryKpiCard({
    required this.label,
    required this.piasters,
    required this.color,
    required this.bg,
  });

  final String label;
  final int piasters;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsetsDirectional.all(12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(label, style: TextStyle(fontSize: 12, color: color)),
            const SizedBox(height: 4),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                Money.fromPiasters(piasters).formatEgp(),
                style: AppTypography.tabular(
                  TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: color,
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
