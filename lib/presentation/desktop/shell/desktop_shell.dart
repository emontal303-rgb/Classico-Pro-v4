import 'package:classico_pro/app/app_routes.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/presentation/desktop/shell/desktop_status_bar.dart';
import 'package:classico_pro/presentation/desktop/shell/desktop_top_bar.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Main Desktop workspace layout: top 8-page navigation bar, active module
/// surface, and compact bottom status bar.
class DesktopShell extends StatelessWidget {
  const DesktopShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    final AppTokens tokens = AppTokens.of(context);
    final int currentIndex = navigationShell.currentIndex;
    final AppDestination activeDestination = AppRoutes.byIndex(currentIndex);

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: Column(
        children: <Widget>[
          DesktopTopBar(
            currentIndex: currentIndex,
            onSelectIndex: (int index) {
              navigationShell.goBranch(
                index,
                initialLocation: index == currentIndex,
              );
            },
          ),
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(color: tokens.canvas),
              child: navigationShell,
            ),
          ),
          DesktopStatusBar(activeDestination: activeDestination),
        ],
      ),
    );
  }
}
