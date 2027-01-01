import 'dart:async';

import 'package:classico_pro/app/app_providers.dart';
import 'package:classico_pro/app/app_shell_router.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/diagnostics/global_error_boundary.dart';
import 'package:classico_pro/core/diagnostics/rotating_logger.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final RotatingLogger logger = RotatingLogger();
  GlobalErrorBoundary.install(logger);
  unawaited(logger.pruneExpired());
  unawaited(logger.info('Boot', 'Starting Classico Pro v4 (Sprint 1 shell).'));

  if (AppShellRouter.isNativeDesktopPlatform) {
    await windowManager.ensureInitialized();
    const WindowOptions windowOptions = WindowOptions(
      size: Size(1280, 760),
      minimumSize: Size(1024, 640),
      center: true,
      skipTaskbar: false,
      title: 'Classico Pro',
      titleBarStyle: TitleBarStyle.normal,
    );
    await windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.setBackgroundColor(AppTokens.dark.canvas);
      await windowManager.show();
      await windowManager.maximize();
      await windowManager.focus();
    });
  }

  runApp(
    ProviderScope(
      overrides: [
        loggerProvider.overrideWithValue(logger),
        localTenantWipeCallbackProvider.overrideWith(
          (Ref ref) => () => ref.read(appDatabaseProvider).wipeAllTenantData(),
        ),
      ],
      child: const AppShellRouter(),
    ),
  );
}
