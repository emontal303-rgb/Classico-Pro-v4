import 'dart:async';

import 'package:classico_pro/app/app_providers.dart';
import 'package:classico_pro/core/backup/backup_scheduler.dart';
import 'package:classico_pro/core/security/incoming_link_watcher.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/sync/sync_controller.dart';
import 'package:classico_pro/core/theme/app_tokens.dart';
import 'package:classico_pro/core/theme/app_typography.dart';
import 'package:classico_pro/core/ui_services/queued_dialog_service.dart';
import 'package:classico_pro/core/updates/update_controller.dart';
import 'package:classico_pro/presentation/mobile/auth/mobile_auth_gate.dart';
import 'package:classico_pro/presentation/mobile/licensing/mobile_incoming_link_dialog.dart';
import 'package:classico_pro/presentation/mobile/licensing/mobile_license_lock_screen.dart';
import 'package:classico_pro/presentation/mobile/overlays/mobile_dialog_host.dart';
import 'package:classico_pro/presentation/mobile/overlays/mobile_toast_host.dart';
import 'package:classico_pro/presentation/mobile/router/mobile_router.dart';
import 'package:classico_pro/presentation/mobile/theme/mobile_tokens.dart';
import 'package:classico_pro/presentation/mobile/updates/mobile_update_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Root Android Mobile application shell.
///
/// Completely separate from the desktop shell.
class MobileApp extends ConsumerStatefulWidget {
  const MobileApp({super.key, this.enableAutoUpdateChecks = false});

  final bool enableAutoUpdateChecks;

  @override
  ConsumerState<MobileApp> createState() => _MobileAppState();
}

class _MobileAppState extends ConsumerState<MobileApp> {
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    _router = createMobileRouter();
    if (widget.enableAutoUpdateChecks) {
      Future<void>.microtask(() {
        ref.read(updateProvider.notifier).startScheduledChecks();
        ref.read(backupSchedulerProvider.notifier).start();
        ref.read(syncProvider.notifier).startAutoSync();
        ref.read(incomingLinkWatcherProvider.notifier).start();
      });
    }
  }

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeMode themeMode = ref.watch(themeModeProvider);
    final double textScale = ref.watch(textScaleProvider);
    final AppTokens activeTokens = themeMode == ThemeMode.light
        ? AppTokens.light
        : AppTokens.dark;

    final SystemUiOverlayStyle overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: activeTokens.isDark
          ? Brightness.light
          : Brightness.dark,
      systemNavigationBarColor: activeTokens.surfaceHeader,
      systemNavigationBarIconBrightness: activeTokens.isDark
          ? Brightness.light
          : Brightness.dark,
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlayStyle,
      child: MaterialApp.router(
        title: 'Classico Pro',
        debugShowCheckedModeBanner: false,
        theme: MobileDesignSystem.buildTheme(AppTokens.light),
        darkTheme: MobileDesignSystem.buildTheme(AppTokens.dark),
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
              data: media.copyWith(
                textScaler: AppTypography.scalerFor(textScale),
              ),
              child: _MobileOverlayFrame(
                routeChild: child ?? const SizedBox.shrink(),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Hosts a root [Overlay] above [Navigator] so Android text selection handles,
/// context menus, and `Tooltip`s inside global overlays always resolve cleanly.
class _MobileOverlayFrame extends ConsumerStatefulWidget {
  const _MobileOverlayFrame({required this.routeChild});

  final Widget routeChild;

  @override
  ConsumerState<_MobileOverlayFrame> createState() =>
      _MobileOverlayFrameState();
}

class _MobileOverlayFrameState extends ConsumerState<_MobileOverlayFrame> {
  late final OverlayEntry _entry;
  bool _linkDialogOpen = false;

  @override
  void initState() {
    super.initState();
    _entry = OverlayEntry(builder: _buildStack);
  }

  void _maybePromptIncomingLink(
    BuildContext context,
    WidgetRef ref,
    IncomingLinkState next,
  ) {
    final IncomingLinkRequest? req = next.nextToPrompt;
    if (req == null || _linkDialogOpen) return;
    _linkDialogOpen = true;
    ref.read(incomingLinkWatcherProvider.notifier).dismissTemporarily(req.id);
    WidgetsBinding.instance.addPostFrameCallback((Duration _) {
      if (!mounted) {
        _linkDialogOpen = false;
        return;
      }
      unawaited(
        showMobileIncomingLinkDialog(context, ref, req).whenComplete(() {
          _linkDialogOpen = false;
        }),
      );
    });
  }

  @override
  void didUpdateWidget(covariant _MobileOverlayFrame oldWidget) {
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
        final bool dialogOpen =
            licenseLocked ||
            needsAuth ||
            ref.watch(queuedDialogProvider) != null;
        return Stack(
          children: <Widget>[
            ExcludeFocus(
              excluding: dialogOpen,
              child: Column(
                children: <Widget>[
                  if (!licenseLocked && !needsAuth)
                    const MobileUpdateBanner(),
                  Expanded(child: widget.routeChild),
                ],
              ),
            ),
            if (licenseLocked)
              Positioned.fill(
                child: MobileLicenseLockScreen(license: license),
              ),
            if (needsAuth)
              const Positioned.fill(
                child: MobileAuthGate(),
              ),
            const MobileDialogHost(),
            const MobileToastHost(),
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
