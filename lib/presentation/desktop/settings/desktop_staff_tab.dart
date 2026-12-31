import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/settings/branch_scope_controller.dart';
import 'package:classico_pro/core/settings/staff_admin_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/desktop/common/desktop_data_grid.dart';
import 'package:classico_pro/presentation/desktop/settings/desktop_staff_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class DesktopStaffTab extends ConsumerStatefulWidget {
  const DesktopStaffTab({super.key});

  @override
  ConsumerState<DesktopStaffTab> createState() => _DesktopStaffTabState();
}

class _DesktopStaffTabState extends ConsumerState<DesktopStaffTab> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(
      () => ref.read(staffAdminProvider.notifier).refresh(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final StaffAdminState state = ref.watch(staffAdminProvider);
    final bool readOnly = ref.watch(branchScopeProvider).isReadOnlyView;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            SizedBox(
              width: 240,
              child: TextField(
                decoration: const InputDecoration(
                  hintText: 'بحث باسم الموظف...',
                  isDense: true,
                  prefixIcon: Icon(AppIcons.search, size: 16),
                ),
                onChanged: (String v) =>
                    ref.read(staffAdminProvider.notifier).setSearch(v),
              ),
            ),
            FilledButton.icon(
              onPressed: readOnly
                  ? null
                  : () => showDesktopStaffEditorDialog(context, ref, null),
              icon: AppIcons.build(AppIcons.userPlus, size: 16, color: tokens.onAccent),
              label: const Text('إضافة موظف'),
            ),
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
            child: DesktopDataGrid(
              minWidth: 700,
              columns: const <DesktopGridColumn>[
                DesktopGridColumn(label: 'الموظف', flex: 2),
                DesktopGridColumn(label: 'الدور', fixedWidth: 100),
                DesktopGridColumn(label: 'دورة الراتب', fixedWidth: 90),
                DesktopGridColumn(label: 'الراتب الأساسي', fixedWidth: 115),
                DesktopGridColumn(label: 'المتبقي', fixedWidth: 115),
                DesktopGridColumn(label: 'إجراءات', fixedWidth: 176, alignment: AlignmentDirectional.center),
              ],
              rows: state.filtered.map((StaffAdminVm emp) {
                return DesktopGridRow(
                  key: ValueKey<String>(emp.id),
                  cells: <Widget>[
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          emp.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            '@${emp.username}${emp.hasPin ? ' · PIN' : ''}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsetsDirectional.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: emp.role == 'admin' ? tokens.purpleSoft : tokens.infoSoft,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        _roleLabel(emp.role),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: emp.role == 'admin' ? tokens.purple : tokens.info,
                        ),
                      ),
                    ),
                    Text(emp.salaryCycle == 'weekly' ? 'أسبوعي' : 'شهري'),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        Money.fromPiasters(emp.baseSalaryPiasters).formatEgp(),
                        style: AppTypography.tabular(const TextStyle(fontSize: 13)),
                      ),
                    ),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        Money.fromPiasters(emp.remainingSalaryPiasters).formatEgp(),
                        style: AppTypography.tabular(
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: tokens.success),
                        ),
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        IconButton(
                          tooltip: 'تخصيص الصلاحيات',
                          onPressed: readOnly || emp.isProtectedAdmin
                              ? null
                              : () => showDesktopStaffPermissionsDialog(context, ref, emp),
                          icon: AppIcons.build(
                            AppIcons.shield,
                            size: 18,
                            color: emp.isProtectedAdmin ? tokens.textMuted : tokens.accent,
                          ),
                        ),
                        IconButton(
                          tooltip: 'تعديل',
                          onPressed: readOnly
                              ? null
                              : () => showDesktopStaffEditorDialog(context, ref, emp),
                          icon: AppIcons.build(AppIcons.edit, size: 17),
                        ),
                        if (!emp.isProtectedAdmin)
                          IconButton(
                            tooltip: 'تعطيل الحساب',
                            onPressed: readOnly ? null : () => _deactivate(emp),
                            icon: AppIcons.build(AppIcons.delete, size: 17, color: tokens.danger),
                          ),
                      ],
                    ),
                  ],
                );
              }).toList(growable: false),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _deactivate(StaffAdminVm emp) async {
    final String? err = await ref
        .read(staffAdminProvider.notifier)
        .softDeactivateStaff(emp.id);
    if (!mounted) return;
    if (err != null) {
      ref.read(toastProvider.notifier).error(err);
    } else {
      ref.read(toastProvider.notifier).info('تم تعطيل حساب ${emp.label}.');
    }
  }

  static String _roleLabel(String role) => switch (role) {
    'admin' => 'مدير',
    'manager' => 'مشرف',
    'cashier' => 'كاشير',
    'waiter' => 'ويتر',
    _ => role,
  };
}
