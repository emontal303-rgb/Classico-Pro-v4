import 'package:classico_pro/app/app_routes.dart';
import 'package:classico_pro/core/icons/app_icons.dart';
import 'package:classico_pro/core/security/access_control_service.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/presentation/mobile/archive/mobile_archive_view.dart';
import 'package:classico_pro/presentation/mobile/customers/mobile_customers_view.dart';
import 'package:classico_pro/presentation/mobile/expenses_hr/mobile_expenses_view.dart';
import 'package:classico_pro/presentation/mobile/gamepad_tester/mobile_gamepad_view.dart';
import 'package:classico_pro/presentation/mobile/gaming_rooms/mobile_gaming_rooms_view.dart';
import 'package:classico_pro/presentation/mobile/home/mobile_home_view.dart';
import 'package:classico_pro/presentation/mobile/inventory_bom/mobile_inventory_view.dart';
import 'package:classico_pro/presentation/mobile/lounge_pos/mobile_lounge_view.dart';
import 'package:classico_pro/presentation/mobile/settings/mobile_settings_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Touch-first Android module host routing all 8 modules directly to their
/// dedicated Mobile implementations (`0%` imports from `desktop/`).
class MobileModuleHostView extends ConsumerWidget {
  const MobileModuleHostView({super.key, required this.destination});

  final AppDestination destination;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AccessControlService acl = ref.watch(accessControlProvider);
    if (destination.section != AppSection.settings &&
        !acl.canView(destination.section.name)) {
      final AppTokens t = AppTokens.of(context);
      return Center(
        child: Padding(
          padding: const EdgeInsetsDirectional.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              AppIcons.build(AppIcons.lock, size: 42, color: t.warning),
              const SizedBox(height: 12),
              Text(
                'لا تملك صلاحية الوصول إلى «${destination.label}»',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
        ),
      );
    }

    return switch (destination.section) {
      AppSection.home => const MobileHomeView(),
      AppSection.monitoring => const MobileGamingRoomsView(),
      AppSection.lounge => const MobileLoungeView(),
      AppSection.customers => const MobileCustomersView(),
      AppSection.expenses => const MobileExpensesView(),
      AppSection.menu => const MobileInventoryView(),
      AppSection.archive => const MobileArchiveView(),
      AppSection.settings => const MobileSettingsView(),
      AppSection.gamepad => const MobileGamepadView(),
    };
  }
}
