import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/settings/branch_scope_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shared Desktop multi-branch switch + selector + `وضع الاطلاع فقط` warning.
///
/// NOTE (UNDER DEVELOPMENT / قيد التطوير):
/// Multi-branch viewing is currently hidden from the UI because branch
/// creation/management (`createBranch`, edit/delete branches UI) has not been
/// implemented yet. Flip [isFeatureEnabled] to `true` once full branch CRUD
/// is ready in `System` settings.
class DesktopBranchScopeBar extends ConsumerWidget {
  const DesktopBranchScopeBar({super.key, this.onChanged});

  /// Feature flag keeping Multi-Branch UI hidden while under development.
  static const bool isFeatureEnabled = false;

  final ValueChanged<String?>? onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!isFeatureEnabled) return const SizedBox.shrink();
    final AppTokens tokens = AppTokens.of(context);
    final BranchScopeState scope = ref.watch(branchScopeProvider);
    final StaffSession? staff = ref.watch(activeStaffSessionProvider);
    final bool isAdmin = staff?.isAdmin ?? false;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          spacing: 10,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                AppIcons.build(
                  AppIcons.buildings,
                  size: 18,
                  color: tokens.accent,
                ),
                const SizedBox(width: 6),
                Text(
                  'رؤية الفروع المتعددة',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(width: 4),
                Switch(
                  value: scope.multiBranchEnabled,
                  onChanged: isAdmin
                      ? (bool v) async {
                          await ref
                              .read(branchScopeProvider.notifier)
                              .toggleMultiBranch(v);
                          onChanged?.call(
                            ref.read(branchScopeProvider).effectiveBranchId,
                          );
                        }
                      : null,
                ),
              ],
            ),
            if (scope.multiBranchEnabled)
              SizedBox(
                width: 220,
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: switch (scope.mode) {
                    BranchSelectionMode.all => '__all__',
                    BranchSelectionMode.local => '__local__',
                    BranchSelectionMode.specific =>
                      scope.selectedBranchId ?? '__local__',
                  },
                  decoration: const InputDecoration(
                    labelText: 'الفرع المعروض',
                    isDense: true,
                  ),
                  items: <DropdownMenuItem<String>>[
                    const DropdownMenuItem(
                      value: '__local__',
                      child: Text('الفرع الحالي (محلي)'),
                    ),
                    const DropdownMenuItem(
                      value: '__all__',
                      child: Text('كل الفروع'),
                    ),
                    for (final b in scope.branches)
                      DropdownMenuItem(value: b.id, child: Text(b.name)),
                  ],
                  onChanged: (String? v) {
                    final notifier = ref.read(branchScopeProvider.notifier);
                    if (v == '__all__') {
                      notifier.selectAll();
                    } else if (v == '__local__' || v == null) {
                      notifier.selectLocal();
                    } else {
                      notifier.selectBranch(v);
                    }
                    onChanged?.call(
                      ref.read(branchScopeProvider).effectiveBranchId,
                    );
                  },
                ),
              ),
          ],
        ),
        if (scope.isReadOnlyView) ...<Widget>[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 12,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: tokens.warningSoft,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: tokens.warning),
            ),
            child: Row(
              children: <Widget>[
                AppIcons.build(
                  AppIcons.lockSimple,
                  size: 16,
                  color: tokens.warning,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'وضع الاطلاع فقط — التعديل والحذف وتقفيل الوردية مقفلة أثناء عرض (${scope.activeLabel}).',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: tokens.warning,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
