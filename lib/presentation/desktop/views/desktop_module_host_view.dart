import 'package:classico_pro/app/app_routes.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/access_control_service.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/presentation/desktop/archive/desktop_archive_view.dart';
import 'package:classico_pro/presentation/desktop/customers/desktop_customers_view.dart';
import 'package:classico_pro/presentation/desktop/expenses_hr/desktop_expenses_view.dart';
import 'package:classico_pro/presentation/desktop/gamepad_tester/desktop_gamepad_view.dart';
import 'package:classico_pro/presentation/desktop/gaming_rooms/desktop_gaming_rooms_view.dart';
import 'package:classico_pro/presentation/desktop/home/desktop_home_view.dart';
import 'package:classico_pro/presentation/desktop/inventory_bom/desktop_inventory_view.dart';
import 'package:classico_pro/presentation/desktop/lounge_pos/desktop_lounge_view.dart';
import 'package:classico_pro/presentation/desktop/settings/desktop_settings_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Desktop module host routing all 8 modules directly to their dedicated
/// Windows Desktop implementations (`0%` imports from `mobile/`).
class DesktopModuleHostView extends ConsumerWidget {
  const DesktopModuleHostView({super.key, required this.destination});

  final AppDestination destination;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AccessControlService acl = ref.watch(accessControlProvider);
    if (destination.section != AppSection.settings &&
        !acl.canView(destination.section.name)) {
      final AppTokens t = AppTokens.of(context);
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            AppIcons.build(AppIcons.lock, size: 42, color: t.warning),
            const SizedBox(height: 12),
            Text(
              'لا تملك صلاحية الوصول إلى «${destination.label}»',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
        ),
      );
    }

    return switch (destination.section) {
      AppSection.home => const DesktopHomeView(),
      AppSection.monitoring => const DesktopGamingRoomsView(),
      AppSection.lounge => const DesktopLoungeView(),
      AppSection.customers => const DesktopCustomersView(),
      AppSection.expenses => const DesktopExpensesView(),
      AppSection.menu => const DesktopInventoryView(),
      AppSection.archive => const DesktopArchiveView(),
      AppSection.settings => const DesktopSettingsView(),
      AppSection.gamepad => const DesktopGamepadView(),
    };
  }
}
