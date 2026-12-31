import 'package:classico_pro/core/accounting/money.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/rbac_catalog.dart';
import 'package:classico_pro/core/settings/branch_scope_controller.dart';
import 'package:classico_pro/core/settings/salaries_controller.dart';
import 'package:classico_pro/core/settings/staff_admin_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class MobileStaffTab extends ConsumerStatefulWidget {
  const MobileStaffTab({super.key});

  @override
  ConsumerState<MobileStaffTab> createState() => _MobileStaffTabState();
}

class _MobileStaffTabState extends ConsumerState<MobileStaffTab> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(
      () => ref.read(staffAdminProvider.notifier).refresh(),
    );
  }

  String _roleAr(String role) => switch (role.toLowerCase()) {
    'admin' || 'manager' => 'مدير',
    'supervisor' => 'مشرف',
    'waiter' => 'ويتر',
    _ => 'كاشير',
  };

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final StaffAdminState state = ref.watch(staffAdminProvider);
    final bool readOnly = ref.watch(branchScopeProvider).isReadOnlyView;

    return ListView(
      padding: const EdgeInsetsDirectional.all(14),
      children: <Widget>[
        TextField(
          decoration: const InputDecoration(
            hintText: 'بحث باسم الموظف...',
            isDense: true,
            prefixIcon: Icon(AppIcons.search, size: 18),
          ),
          onChanged: (String v) =>
              ref.read(staffAdminProvider.notifier).setSearch(v),
        ),
        const SizedBox(height: 10),
        for (final StaffAdminVm emp in state.filtered)
          Card(
            margin: const EdgeInsetsDirectional.only(bottom: 8),
            child: ListTile(
              title: Text(emp.label, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Row(
                children: <Widget>[
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text('@${emp.username}'),
                  ),
                  Text(' · ${_roleAr(emp.role)}'),
                ],
              ),
              trailing: emp.isProtectedAdmin || readOnly
                  ? null
                  : IconButton(
                      tooltip: 'تخصيص الصلاحيات',
                      icon: AppIcons.build(AppIcons.shield, color: tokens.accent),
                      onPressed: () => _openPermissionsSheet(emp),
                    ),
            ),
          ),
      ],
    );
  }

  Future<void> _openPermissionsSheet(StaffAdminVm emp) async {
    Map<String, AccessLevel> working = Map<String, AccessLevel>.from(emp.permissions);
    final bool? saved = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setLocal) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.78,
            child: Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsetsDirectional.all(14),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'صلاحيات ${emp.label}',
                          style: Theme.of(ctx).textTheme.titleMedium,
                        ),
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(84, 48),
                        ),
                        onPressed: () => Navigator.of(ctx).pop(true),
                        child: const Text('حفظ'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsetsDirectional.symmetric(horizontal: 14),
                    children: RbacCatalog.modules.map((RbacModuleDef m) {
                      return Padding(
                        padding: EdgeInsetsDirectional.only(
                          start: m.parentKey != null ? 16 : 0,
                          bottom: 8,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              m.label,
                              style: TextStyle(
                                fontWeight: m.parentKey == null
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 4),
                            SegmentedButton<AccessLevel>(
                              showSelectedIcon: false,
                              segments: const <ButtonSegment<AccessLevel>>[
                                ButtonSegment(value: AccessLevel.hidden, label: Text('مخفي')),
                                ButtonSegment(value: AccessLevel.view, label: Text('رؤية')),
                                ButtonSegment(value: AccessLevel.full, label: Text('تحكم')),
                              ],
                              selected: <AccessLevel>{
                                working[m.key] ?? AccessLevel.hidden,
                              },
                              onSelectionChanged: (Set<AccessLevel> s) =>
                                  setLocal(() {
                                    working = RbacCatalog.applyCascade(
                                      working,
                                      m.key,
                                      s.first,
                                    );
                                  }),
                            ),
                          ],
                        ),
                      );
                    }).toList(growable: false),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (saved != true) return;
    final String? err = await ref
        .read(staffAdminProvider.notifier)
        .updatePermissions(userId: emp.id, permissions: working);
    if (!mounted) return;
    if (err != null) {
      ref.read(toastProvider.notifier).error(err);
    } else {
      ref.read(toastProvider.notifier).success('تم تحديث الصلاحيات.');
    }
  }
}

class MobileSalariesTab extends ConsumerStatefulWidget {
  const MobileSalariesTab({super.key});

  @override
  ConsumerState<MobileSalariesTab> createState() => _MobileSalariesTabState();
}

class _MobileSalariesTabState extends ConsumerState<MobileSalariesTab> {
  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() => ref.read(salariesProvider.notifier).refresh());
  }

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final SalariesState state = ref.watch(salariesProvider);

    return ListView(
      padding: const EdgeInsetsDirectional.all(14),
      children: <Widget>[
        _MobKpi('إجمالي الرواتب', state.totalBasePiasters, tokens.info, tokens.infoSoft),
        const SizedBox(height: 8),
        _MobKpi('المسحوبات', state.totalWithdrawalsPiasters, tokens.warning, tokens.warningSoft),
        const SizedBox(height: 8),
        _MobKpi('المتبقي صرفه', state.totalRemainingPiasters, tokens.success, tokens.successSoft),
        const SizedBox(height: 12),
        for (final EmployeeSalarySummaryVm e in state.employees)
          Card(
            margin: const EdgeInsetsDirectional.only(bottom: 8),
            child: ListTile(
              title: Text(e.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                'الأساسي: ${Money.fromPiasters(e.baseSalaryPiasters).formatEgp()} · مسحوب: ${Money.fromPiasters(e.unsettledWithdrawalsPiasters).formatEgp()}',
              ),
              trailing: Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  Money.fromPiasters(e.remainingPiasters).formatEgp(),
                  style: AppTypography.tabular(
                    TextStyle(
                      fontWeight: FontWeight.w800,
                      color: e.remainingPiasters < 0
                          ? tokens.danger
                          : tokens.success,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _MobKpi extends StatelessWidget {
  const _MobKpi(this.label, this.piasters, this.color, this.bg);

  final String label;
  final int piasters;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsetsDirectional.all(12),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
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
              TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 15),
            ),
          ),
        ),
      ],
    ),
  );
}
