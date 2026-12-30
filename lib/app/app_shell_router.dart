import 'dart:io';

import 'package:classico_pro/presentation/desktop/desktop_app.dart';
import 'package:classico_pro/presentation/mobile/mobile_app.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Single platform routing entry point guaranteeing 0% shared layout code
/// between Windows Desktop (`DesktopApp`) and Android Mobile (`MobileApp`).
class AppShellRouter extends StatelessWidget {
  const AppShellRouter({
    super.key,
    this.isDesktopOverride,
    this.enableWindowManager,
  });

  final bool? isDesktopOverride;
  final bool? enableWindowManager;

  static bool get isNativeDesktopPlatform {
    if (kIsWeb) {
      return false;
    }
    return Platform.isWindows || Platform.isLinux || Platform.isMacOS;
  }

  @override
  Widget build(BuildContext context) {
    final bool useDesktop = isDesktopOverride ?? isNativeDesktopPlatform;
    if (useDesktop) {
      return DesktopApp(
        enableWindowManager: enableWindowManager ?? isNativeDesktopPlatform,
      );
    }
    return MobileApp(enableAutoUpdateChecks: isDesktopOverride == null);
  }
}
