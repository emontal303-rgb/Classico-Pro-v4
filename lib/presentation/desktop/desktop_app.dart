import 'dart:async';

import 'package:classico_pro/app/app_providers.dart';
import 'package:classico_pro/app/app_routes.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/queued_dialog_service.dart';
import 'package:classico_pro/core/updates/update_controller.dart';
import 'package:classico_pro/presentation/desktop/auth/desktop_auth_gate.dart';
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
  late final GoRouter _router;
  bool _confirmingClose = false;

  @override
  void initState() {
    super.initState();
    _router = createDesktopRouter();
    if (widget.enableWindowManager) {
      windowManager.addListener(this);
      unawaited(windowManager.setPreventClose(true));
      Future<void>.microtask(
        () => ref.read(updateProvider.notifier).startScheduledChecks(),
      );
    }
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
        await windowManager.setPreventClose(false);
        await windowManager.destroy();
      }
    } finally {
      _confirmingClose = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeMode themeMode = ref.watch(themeModeProvider);
    final double textScale = ref.watch(textScaleProvider);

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

  @override
  void initState() {
    super.initState();
    _entry = OverlayEntry(builder: _buildStack);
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
              child: Column(
                children: <Widget>[
                  if (!licenseLocked && !needsAuth)
                    const DesktopUpdateBanner(),
                  Expanded(child: widget.routeChild),
                ],
              ),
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

class _DesktopShortcuts extends ConsumerWidget {
  const _DesktopShortcuts({
    required this.router,
    required this.child,
  });

  final GoRouter router;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void goIfUnblocked(int index) {
      final LicenseState license = ref.read(licenseProvider);
      if ((!license.isHydrating && !license.isAllowed) ||
          ref.read(queuedDialogProvider) != null ||
          ref.read(commandPaletteOpenProvider)) {
        return;
      }
      router.go(AppRoutes.destinations[index].path);
    }

    final Map<ShortcutActivator, VoidCallback> bindings =
        <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.keyK, control: true): () {
            final LicenseState license = ref.read(licenseProvider);
            if ((!license.isHydrating && !license.isAllowed) ||
                ref.read(queuedDialogProvider) != null) {
              return;
            }
            ref.read(commandPaletteOpenProvider.notifier).toggle();
          },
          const SingleActivator(LogicalKeyboardKey.escape): () {
            final DialogRequest? dialog = ref.read(queuedDialogProvider);
            if (dialog != null) {
              if (dialog.barrierDismissible) {
                ref.read(queuedDialogProvider.notifier).dismissActive();
              }
              return;
            }
            if (ref.read(commandPaletteOpenProvider)) {
              ref.read(commandPaletteOpenProvider.notifier).close();
            }
          },
          const SingleActivator(LogicalKeyboardKey.f1): () => goIfUnblocked(0),
          const SingleActivator(LogicalKeyboardKey.f2): () => goIfUnblocked(1),
          const SingleActivator(LogicalKeyboardKey.f3): () => goIfUnblocked(2),
          const SingleActivator(LogicalKeyboardKey.f4): () => goIfUnblocked(3),
          const SingleActivator(LogicalKeyboardKey.f5): () => goIfUnblocked(4),
          const SingleActivator(LogicalKeyboardKey.f6): () => goIfUnblocked(5),
          const SingleActivator(LogicalKeyboardKey.f7): () => goIfUnblocked(6),
          const SingleActivator(LogicalKeyboardKey.f8): () => goIfUnblocked(7),
        };

    return CallbackShortcuts(
      bindings: bindings,
      child: Focus(autofocus: true, child: child),
    );
  }
}
