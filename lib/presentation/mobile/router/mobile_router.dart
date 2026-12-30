import 'package:classico_pro/app/app_routes.dart';
import 'package:classico_pro/presentation/mobile/shell/mobile_shell.dart';
import 'package:classico_pro/presentation/mobile/views/mobile_module_host_view.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Builds the dedicated Android Mobile `GoRouter` covering all 8 destinations
/// (4 direct tabs in bottom navigation + 4 reachable via the "المزيد" sheet).
GoRouter createMobileRouter({String initialLocation = AppRoutes.monitoring}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: <RouteBase>[
      StatefulShellRoute.indexedStack(
        builder: (
          BuildContext context,
          GoRouterState state,
          StatefulNavigationShell navigationShell,
        ) {
          return MobileShell(navigationShell: navigationShell);
        },
        branches: AppRoutes.destinations
            .map(
              (AppDestination destination) => StatefulShellBranch(
                routes: <RouteBase>[
                  GoRoute(
                    path: destination.path,
                    pageBuilder: (BuildContext context, GoRouterState state) {
                      return NoTransitionPage<void>(
                        key: state.pageKey,
                        child: MobileModuleHostView(destination: destination),
                      );
                    },
                  ),
                ],
              ),
            )
            .toList(growable: false),
      ),
    ],
  );
}
