import 'dart:async';

import 'package:classico_pro/app/app_providers.dart';
import 'package:classico_pro/app/app_routes.dart';
import 'package:classico_pro/core/backup/backup_scheduler.dart';
import 'package:classico_pro/core/backup/silent_exit_backup.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/security/incoming_link_watcher.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/sync/sync_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/queued_dialog_service.dart';
import 'package:classico_pro/core/updates/update_controller.dart';
import 'package:classico_pro/presentation/desktop/auth/desktop_auth_gate.dart';
import 'package:classico_pro/presentation/desktop/licensing/desktop_incoming_link_dialog.dart';
import 'package:classico_pro/presentation/desktop/licensing/desktop_license_lock_screen.dart';
import 'package:classico_pro/presentation/desktop/overlays/desktop_command_palette.dart';
import 'package:classico_pro/presentation/desktop/overlays/desktop_dialog_host.dart';
import 'package:classico_pro/presentation/desktop/overlays/desktop_toast_host.dart';
import 'package:classico_pro/presentation/desktop/router/desktop_router.dart';
import 'package:classico_pro/presentation/desktop/theme/desktop_tokens.dart';
import 'package:classico_pro/presentation/desktop/updates/desktop_update_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:window_manager/window_manager.dart';

/// Root Windows Desktop application shell.
///
/// Completely separate from the mobile shell.
class DesktopApp extends ConsumerStatefulWidget {
  const DesktopApp({
    super.key,
    this.enableWindowManager = false,
  });

  final bool enableWindowManager;

  @override
  ConsumerState<DesktopApp> createState() => _DesktopAppState();
}

class _DesktopAppState extends ConsumerState<DesktopApp> with WindowListener {
  static const MethodChannel _windowThemeChannel =
      MethodChannel('classico_pro/window_theme');
  late final GoRouter _router;
  bool _confirmingClose = false;
  bool? _lastAppliedDark;

  @override
  void initState() {
    super.initState();
    _router = createDesktopRouter();
    if (widget.enableWindowManager) {
      windowManager.addListener(this);
      unawaited(windowManager.setPreventClose(true));
      Future<void>.microtask(() {
        _syncNativeWindowTheme(ref.read(themeModeProvider) != ThemeMode.light);
        ref.read(updateProvider.notifier).startScheduledChecks();
        ref.read(backupSchedulerProvider.notifier).start();
        unawaited(ref.read(syncProvider.notifier).startAutoSync());
        ref.read(incomingLinkWatcherProvider.notifier).start();
      });
    }
  }

  void _syncNativeWindowTheme(bool isDark) {
    if (!widget.enableWindowManager || _lastAppliedDark == isDark) {
      return;
    }
    _lastAppliedDark = isDark;
    unawaited(
      _windowThemeChannel
          .invokeMethod<bool>('setDarkMode', isDark)
          .onError((Object _, StackTrace _) => false),
    );
    unawaited(
      windowManager
          .setBackgroundColor(
            isDark ? AppTokens.dark.canvas : AppTokens.light.canvas,
          )
          .onError((Object _, StackTrace _) {
            debugPrint('DesktopApp: failed to sync native window background.');
          }),
    );
  }

  @override
  void dispose() {
    if (widget.enableWindowManager) {
      windowManager.removeListener(this);
    }
    _router.dispose();
    super.dispose();
  }

  @override
  void onWindowClose() {
    if (!widget.enableWindowManager || _confirmingClose) {
      return;
    }
    unawaited(_handleWindowClose());
  }

  Future<void> _handleWindowClose() async {
    _confirmingClose = true;
    try {
      final bool isPrevented = await windowManager.isPreventClose();
      if (!isPrevented) {
        return;
      }
      final bool confirmed = await ref
          .read(queuedDialogProvider.notifier)
          .showConfirm(
            title: 'تأكيد إغلاق البرنامج',
            message: 'هل تريد إغلاق Classico Pro الآن؟',
            tone: DialogTone.warning,
            confirmLabel: 'إغلاق',
            cancelLabel: 'البقاء',
          );
      if (confirmed) {
        // Hide immediately so exit feels instant while silent backup & WAL flush run.
        await windowManager.hide();
        await windowManager.setPreventClose(false);
        await runSilentBackupOnExit(
          db: ref.read(appDatabaseProvider),
          tenantId: ref.read(activeStaffSessionProvider)?.tenantId,
        );
        try {
          await ref.read(appDatabaseProvider).close().timeout(const Duration(seconds: 3));
        } on Object catch (e) {
          debugPrint('DesktopApp: database close skipped on exit: $e');
        }
        await windowManager.close();
      }
    } finally {
      _confirmingClose = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeMode themeMode = ref.watch(themeModeProvider);
    final double textScale = ref.watch(textScaleProvider);
    ref.listen<ThemeMode>(themeModeProvider, (ThemeMode? _, ThemeMode next) {
      _syncNativeWindowTheme(next != ThemeMode.light);
    });
    if (_lastAppliedDark == null) {
      WidgetsBinding.instance.addPostFrameCallback((Duration _) {
        if (mounted) {
          _syncNativeWindowTheme(themeMode != ThemeMode.light);
        }
      });
    }

    return MaterialApp.router(
      title: 'Classico Pro',
      debugShowCheckedModeBanner: false,
      theme: DesktopDesignSystem.buildTheme(AppTokens.light),
      darkTheme: DesktopDesignSystem.buildTheme(AppTokens.dark),
      themeMode: themeMode,
      locale: const Locale('ar'),
      supportedLocales: const <Locale>[Locale('ar'), Locale('en')],
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: _router,
      builder: (BuildContext context, Widget? child) {
        final MediaQueryData media = MediaQuery.of(context);
        return Directionality(
          textDirection: TextDirection.rtl,
          child: MediaQuery(
            data: media.copyWith(textScaler: AppTypography.scalerFor(textScale)),
            child: _DesktopShortcuts(
              router: _router,
              child: _DesktopOverlayFrame(
                router: _router,
                routeChild: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Hosts a root [Overlay] above [Navigator] so `TextField` context menus,
/// selection toolbars, and `Tooltip`s inside global overlays always resolve
/// a valid [Overlay] ancestor.
class _DesktopOverlayFrame extends ConsumerStatefulWidget {
  const _DesktopOverlayFrame({
    required this.router,
    required this.routeChild,
  });

  final GoRouter router;
  final Widget routeChild;

  @override
  ConsumerState<_DesktopOverlayFrame> createState() =>
      _DesktopOverlayFrameState();
}

class _DesktopOverlayFrameState extends ConsumerState<_DesktopOverlayFrame> {
  late final OverlayEntry _entry;
  bool _linkDialogOpen = false;

  @override
  void initState() {
    super.initState();
    _entry = OverlayEntry(builder: _buildStack);
  }

  void _maybePromptIncomingLink(BuildContext ctx, WidgetRef ref, IncomingLinkState next) {
    final IncomingLinkRequest? req = next.nextToPrompt;
    if (req == null || _linkDialogOpen) return;
    _linkDialogOpen = true;
    ref.read(incomingLinkWatcherProvider.notifier).dismissTemporarily(req.id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) { _linkDialogOpen = false; return; }
      unawaited(showDesktopIncomingLinkDialog(ctx, ref, req).whenComplete(() => _linkDialogOpen = false));
    });
  }

  @override
  void didUpdateWidget(covariant _DesktopOverlayFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _entry.markNeedsBuild();
      }
    });
  }

  Widget _buildStack(BuildContext context) {
    return Consumer(
      builder: (BuildContext context, WidgetRef ref, Widget? _) {
        ref.listen<IncomingLinkState>(
          incomingLinkWatcherProvider,
          (IncomingLinkState? _, IncomingLinkState next) =>
              _maybePromptIncomingLink(context, ref, next),
        );
        final LicenseState license = ref.watch(licenseProvider);
        final StaffSession? staff = ref.watch(activeStaffSessionProvider);
        final bool licenseLocked = !license.isHydrating && !license.isAllowed;
        final bool needsAuth = !licenseLocked && staff == null;
        final bool modalOpen =
            licenseLocked ||
            needsAuth ||
            ref.watch(commandPaletteOpenProvider) ||
            ref.watch(queuedDialogProvider) != null;
        return Stack(
          children: <Widget>[
            ExcludeFocus(
              excluding: modalOpen,
              child: widget.routeChild,
            ),
            if (!licenseLocked && !needsAuth)
              const Positioned(
                left: 0,
                right: 0,
                bottom: 40,
                child: DesktopUpdateBanner(),
              ),
            if (licenseLocked)
              Positioned.fill(
                child: DesktopLicenseLockScreen(license: license),
              ),
            if (needsAuth)
              const Positioned.fill(
                child: DesktopAuthGate(),
              ),
            if (!licenseLocked && !needsAuth)
              DesktopCommandPalette(
                onNavigate: (String path) => widget.router.go(path),
              ),
            const DesktopDialogHost(),
            const DesktopToastHost(),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Overlay(initialEntries: <OverlayEntry>[_entry]);
  }
}

class _DesktopShortcuts extends ConsumerStatefulWidget {
  const _DesktopShortcuts({
    required this.router,
    required this.child,
  });

  final GoRouter router;
  final Widget child;

  @override
  ConsumerState<_DesktopShortcuts> createState() => _DesktopShortcutsState();
}

class _DesktopShortcutsState extends ConsumerState<_DesktopShortcuts> {
  static final Map<LogicalKeyboardKey, int> _sectionKeys =
      <LogicalKeyboardKey, int>{
        LogicalKeyboardKey.f1: 0,
        LogicalKeyboardKey.f2: 1,
        LogicalKeyboardKey.f3: 2,
        LogicalKeyboardKey.f4: 3,
        LogicalKeyboardKey.f5: 4,
        LogicalKeyboardKey.f6: 5,
        LogicalKeyboardKey.f7: 6,
        LogicalKeyboardKey.f8: 7,
      };

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onGlobalKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onGlobalKey);
    super.dispose();
  }

  bool _onGlobalKey(KeyEvent event) {
    if (event is! KeyDownEvent || !mounted) return false;
    final LogicalKeyboardKey key = event.logicalKey;
    final LicenseState license = ref.read(licenseProvider);
    final bool unlocked = license.isHydrating || license.isAllowed;
    final bool ctrl = HardwareKeyboard.instance.isControlPressed;

    if (ctrl && key == LogicalKeyboardKey.keyK) {
      if (!unlocked || ref.read(queuedDialogProvider) != null) return false;
      ref.read(commandPaletteOpenProvider.notifier).toggle();
      return true;
    }

    if (key == LogicalKeyboardKey.escape) {
      final DialogRequest? dialog = ref.read(queuedDialogProvider);
      if (dialog != null) {
        if (dialog.barrierDismissible) {
          ref.read(queuedDialogProvider.notifier).dismissActive();
        }
        return true;
      }
      if (ref.read(commandPaletteOpenProvider)) {
        ref.read(commandPaletteOpenProvider.notifier).close();
        return true;
      }
      return false;
    }

    if (!unlocked ||
        ref.read(activeStaffSessionProvider) == null ||
        ref.read(queuedDialogProvider) != null) {
      return false;
    }

    final int? idx = _sectionKeys[key];
    if (idx != null) {
      if (ref.read(commandPaletteOpenProvider)) {
        ref.read(commandPaletteOpenProvider.notifier).close();
      }
      widget.router.go(AppRoutes.destinations[idx].path);
      return true;
    }

    if (key == LogicalKeyboardKey.f9) {
      if (ref.read(commandPaletteOpenProvider)) {
        ref.read(commandPaletteOpenProvider.notifier).close();
      }
      ref.read(requestedSettingsTabProvider.notifier).request('journal');
      widget.router.go(AppRoutes.settings);
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
