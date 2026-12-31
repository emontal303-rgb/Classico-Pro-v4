import 'dart:async';

import 'package:classico_pro/app/app_providers.dart';
import 'package:classico_pro/app/app_routes.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/icons/brand_assets.dart';
import 'package:classico_pro/core/operations/auth_controller.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/sync/sync_controller.dart';
import 'package:classico_pro/core/sync/sync_models.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/ui_services/connectivity_service.dart';
import 'package:classico_pro/core/ui_services/toast_service.dart';
import 'package:classico_pro/presentation/mobile/auth/mobile_pin_switch_sheet.dart';
import 'package:classico_pro/presentation/mobile/shell/mobile_more_sheet.dart';
import 'package:classico_pro/presentation/mobile/sync/mobile_sync_center_sheet.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Mobile touch-first workspace with `SafeArea`, slim `AppBar`, and 5-tab
/// `NavigationBar` (`الأجهزة`, `الصالة`, `العملاء`, `القائمة`, `المزيد`).
class MobileShell extends ConsumerWidget {
  const MobileShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  int _selectedNavIndex(int branchIndex) {
    final AppDestination active = AppRoutes.byIndex(branchIndex);
    final int primaryIdx = AppRoutes.mobilePrimary.indexWhere(
      (AppDestination d) => d.section == active.section,
    );
    return primaryIdx >= 0 ? primaryIdx : 4;
  }

  Future<void> _onTapDestination(
    BuildContext context,
    int tappedIndex,
    int currentBranchIndex,
  ) async {
    unawaited(HapticFeedback.selectionClick());
    if (tappedIndex == 4) {
      final int? chosenBranch = await showModalBottomSheet<int>(
        context: context,
        isScrollControlled: true,
        builder: (BuildContext sheetContext) =>
            MobileMoreSheet(currentBranchIndex: currentBranchIndex),
      );
      if (!context.mounted || chosenBranch == null) {
        return;
      }
      navigationShell.goBranch(
        chosenBranch,
        initialLocation: chosenBranch == currentBranchIndex,
      );
      return;
    }

    final AppDestination target = AppRoutes.mobilePrimary[tappedIndex];
    final int branchIndex = AppRoutes.destinations.indexOf(target);
    navigationShell.goBranch(
      branchIndex,
      initialLocation: branchIndex == currentBranchIndex,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppTokens tokens = AppTokens.of(context);
    final MobileDesignSystem ms = MobileDesignSystem.of(context);
    final int branchIndex = navigationShell.currentIndex;
    final AppDestination active = AppRoutes.byIndex(branchIndex);
    final ConnectionSnapshot connection = ref.watch(connectivityProvider);
    final SyncStatusSnapshot sync = ref.watch(syncProvider);
    final ThemeMode themeMode = ref.watch(themeModeProvider);
    final bool isDark = themeMode == ThemeMode.dark;

    final (Color connColor, AppIcon connIcon) = switch (connection.kind) {
      ConnectionStatusKind.online => (tokens.success, AppIcons.wifiHigh),
      ConnectionStatusKind.weak => (tokens.warning, AppIcons.cloudWarning),
      ConnectionStatusKind.offline => (tokens.danger, AppIcons.wifiSlash),
      ConnectionStatusKind.checking => (tokens.textMuted, AppIcons.clock),
    };

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (didPop) return;
        if (branchIndex != 0) {
          navigationShell.goBranch(0);
          return;
        }
        ref.read(toastProvider.notifier).info(
          'أنت في الشاشة الرئيسية — استخدم زر الخروج إن أردت إغلاق التطبيق.',
        );
      },
      child: Scaffold(
      backgroundColor: tokens.canvas,
      appBar: AppBar(
        toolbarHeight: ms.appBarHeight,
        titleSpacing: 14,
        title: Row(
          children: <Widget>[
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.asset(
                BrandAssets.appIconPath,
                width: 30,
                height: 30,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.high,
                isAntiAlias: true,
                errorBuilder: (BuildContext _, Object _, StackTrace? _) =>
                    AppIcons.build(
                  AppIcons.monitoringActive,
                  size: 22,
                  color: tokens.accent,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                active.shortLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          ],
        ),
        actions: <Widget>[
          if (ref.watch(activeStaffSessionProvider) != null)
            IconButton(
              tooltip: 'تبديل الكاشير / خروج',
              constraints: BoxConstraints(
                minWidth: ms.minTouchTarget,
                minHeight: ms.minTouchTarget,
              ),
              onPressed: () => unawaited(
                showModalBottomSheet<void>(
                  context: context,
                  builder: (BuildContext sheetCtx) => SafeArea(
                    top: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        ListTile(
                          leading: AppIcons.build(AppIcons.swapUser, size: 22),
                          title: const Text('تبديل الكاشير برمز PIN'),
                          onTap: () {
                            Navigator.of(sheetCtx).pop();
                            unawaited(MobilePinSwitchSheet.show(context));
                          },
                        ),
                        ListTile(
                          leading: AppIcons.build(
                            AppIcons.signOut,
                            size: 22,
                            color: tokens.danger,
                          ),
                          title: Text(
                            'تسجيل الخروج',
                            style: TextStyle(color: tokens.danger),
                          ),
                          onTap: () {
                            Navigator.of(sheetCtx).pop();
                            ref.read(authProvider.notifier).logout();
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              icon: AppIcons.build(
                AppIcons.user,
                size: 20,
                color: tokens.success,
              ),
            ),
          IconButton(
            tooltip: sync.queuedTotal > 0
                ? '${connection.arabicLabel} — معلّق ${sync.queuedTotal}'
                : connection.arabicLabel,
            constraints: BoxConstraints(
              minWidth: ms.minTouchTarget,
              minHeight: ms.minTouchTarget,
            ),
            onPressed: () => unawaited(MobileSyncCenterSheet.show(context)),
            icon: Badge(
              isLabelVisible: sync.queuedTotal > 0 || sync.needsReviewCount > 0,
              backgroundColor: sync.needsReviewCount > 0
                  ? tokens.danger
                  : tokens.warning,
              textColor: sync.needsReviewCount > 0
                  ? Theme.of(context).colorScheme.onError
                  : tokens.onAccent,
              label: Text('${sync.queuedTotal + sync.needsReviewCount}'),
              child: AppIcons.build(
                connIcon,
                size: 20,
                color: connColor,
              ),
            ),
          ),
          IconButton(
            tooltip: isDark ? 'الوضع النهاري' : 'الوضع الليلي',
            constraints: BoxConstraints(
              minWidth: ms.minTouchTarget,
              minHeight: ms.minTouchTarget,
            ),
            onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
            icon: AppIcons.build(
              isDark ? AppIcons.sun : AppIcons.moon,
              size: 20,
              color: tokens.textPrimary,
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: navigationShell,
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: tokens.borderSubtle)),
        ),
        child: SafeArea(
          top: false,
          child: NavigationBar(
            selectedIndex: _selectedNavIndex(branchIndex),
            onDestinationSelected: (int index) => unawaited(
              _onTapDestination(context, index, branchIndex),
            ),
            destinations: <Widget>[
              for (final AppDestination d in AppRoutes.mobilePrimary)
                NavigationDestination(
                  icon: AppIcons.build(
                    d.regularIcon,
                    size: 22,
                    color: tokens.textSecondary,
                  ),
                  selectedIcon: AppIcons.build(
                    d.activeIcon,
                    size: 22,
                    color: tokens.accent,
                  ),
                  label: d.shortLabel,
                ),
              NavigationDestination(
                icon: AppIcons.build(
                  AppIcons.more,
                  size: 22,
                  color: tokens.textSecondary,
                ),
                selectedIcon: AppIcons.build(
                  AppIcons.more,
                  size: 22,
                  color: tokens.accent,
                ),
                label: 'المزيد',
              ),
            ],
          ),
        ),
      ),
    ),
    );
  }
}
