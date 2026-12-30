import 'package:classico_pro/app/app_routes.dart';
import 'package:classico_pro/presentation/desktop/shell/desktop_shell.dart';
import 'package:classico_pro/presentation/desktop/views/desktop_module_host_view.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Builds the dedicated Windows Desktop `GoRouter` with all 8 primary pages
/// preserved inside a stateful indexed stack shell.
GoRouter createDesktopRouter({String initialLocation = AppRoutes.monitoring}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: <RouteBase>[
      StatefulShellRoute.indexedStack(
        builder: (
          BuildContext context,
          GoRouterState state,
          StatefulNavigationShell navigationShell,
        ) {
          return DesktopShell(navigationShell: navigationShell);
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
                        child: DesktopModuleHostView(destination: destination),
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
