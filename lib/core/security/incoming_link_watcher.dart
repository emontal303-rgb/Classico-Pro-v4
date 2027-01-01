import 'dart:async';

import 'package:classico_pro/core/config/app_config.dart';
import 'package:classico_pro/core/database/app_database_provider.dart';
import 'package:classico_pro/core/security/device_link_request_service.dart';
import 'package:classico_pro/core/security/device_session_auth_service.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:classico_pro/core/security/license_service.dart';
import 'package:classico_pro/core/security/staff_session.dart';
import 'package:classico_pro/core/sync/sync_controller.dart';
import 'package:classico_pro/core/ui_services/connectivity_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shared state holding incoming consent-based link requests targeting this device.
class IncomingLinkState {
  const IncomingLinkState({
    this.pending = const <IncomingLinkRequest>[],
    this.isChecking = false,
    this.isBusy = false,
    this.dismissedIds = const <String>{},
  });

  final List<IncomingLinkRequest> pending;
  final bool isChecking;
  final bool isBusy;
  final Set<String> dismissedIds;

  IncomingLinkRequest? get nextToPrompt {
    for (final IncomingLinkRequest req in pending) {
      if (!dismissedIds.contains(req.id)) return req;
    }
    return null;
  }

  IncomingLinkState copyWith({
    List<IncomingLinkRequest>? pending,
    bool? isChecking,
    bool? isBusy,
    Set<String>? dismissedIds,
  }) => IncomingLinkState(
    pending: pending ?? this.pending,
    isChecking: isChecking ?? this.isChecking,
    isBusy: isBusy ?? this.isBusy,
    dismissedIds: dismissedIds ?? this.dismissedIds,
  );
}

/// Polls `device-exchange-token` (`fetch_pending_links`) on unlinked devices
/// so incoming Master link requests pop up automatically (CountMarble parity).
class IncomingLinkWatcher extends Notifier<IncomingLinkState> {
  static const Duration initialDelay = Duration(seconds: 3);
  static const Duration pollInterval = Duration(seconds: 20);

  Timer? _bootTimer;
  Timer? _pollTimer;
  bool _checking = false;

  @override
  IncomingLinkState build() {
    ref.onDispose(() {
      _bootTimer?.cancel();
      _pollTimer?.cancel();
      _bootTimer = null;
      _pollTimer = null;
    });
    return const IncomingLinkState();
  }

  /// Starts automatic polling (call strictly from real app boot, not tests).
  void start() {
    if (_bootTimer != null || _pollTimer != null) return;
    _bootTimer = Timer(initialDelay, () {
      _bootTimer = null;
      if (ref.mounted) unawaited(refreshNow());
    });
    _pollTimer = Timer.periodic(pollInterval, (Timer _) {
      if (ref.mounted) unawaited(refreshNow());
    });
  }

  void dismissTemporarily(String requestId) {
    state = state.copyWith(
      dismissedIds: <String>{...state.dismissedIds, requestId},
    );
  }

  Future<void> refreshNow({bool clearDismissed = false}) async {
    if (_checking || !ref.mounted) return;
    if (!AppConfig.isCloudConfigured) return;
    final LicenseState license = ref.read(licenseProvider);
    if (license.isLinkedSubordinate ||
        license.deviceSerial.isEmpty ||
        license.deviceSerial == '...') {
      return;
    }
    final ConnectionSnapshot conn = ref.read(connectivityProvider);
    if (conn.kind == ConnectionStatusKind.offline) return;

    _checking = true;
    if (ref.mounted) state = state.copyWith(isChecking: true);
    try {
      final List<IncomingLinkRequest> list = await ref
          .read(deviceLinkRequestServiceProvider)
          .fetchIncomingRequests();
      if (!ref.mounted) return;
      state = state.copyWith(
        pending: list,
        isChecking: false,
        dismissedIds: clearDismissed ? const <String>{} : state.dismissedIds,
      );
    } on Object catch (e) {
      debugPrint('IncomingLinkWatcher: fetch skipped ($e)');
      if (ref.mounted) state = state.copyWith(isChecking: false);
    } finally {
      _checking = false;
    }
  }

  Future<bool> hasLocalBusinessData() async {
    try {
      final db = ref.read(appDatabaseProvider);
      final int devCount = (await db.select(db.gamingDevices).get()).length;
      final int sessCount = (await db.select(db.sessions).get()).length;
      final int custCount = (await db.select(db.customers).get()).length;
      return devCount > 0 || sessCount > 0 || custCount > 0;
    } on Object {
      return false;
    }
  }

  Future<String?> approve(IncomingLinkRequest req) async {
    state = state.copyWith(isBusy: true);
    try {
      final DeviceSessionToken token = await ref
          .read(deviceLinkRequestServiceProvider)
          .approveRequest(req.id);
      if (!ref.mounted) return null;

      // Clear local stale data before joining Master tenant so isolation holds.
      await ref.read(appDatabaseProvider).wipeAllTenantData();
      ref.read(activeStaffSessionProvider.notifier).clear();
      await ref.read(licenseProvider.notifier).applyApprovedLinkedSession(token);
      if (!ref.mounted) return null;

      state = const IncomingLinkState();
      unawaited(ref.read(syncProvider.notifier).startAutoSync());
      unawaited(ref.read(syncProvider.notifier).syncNow());
      return null;
    } on Object catch (e) {
      return e.toString().replaceFirst('Bad state: ', '');
    } finally {
      if (ref.mounted) state = state.copyWith(isBusy: false);
    }
  }

  Future<String?> reject(IncomingLinkRequest req) async {
    state = state.copyWith(isBusy: true);
    try {
      await ref.read(deviceLinkRequestServiceProvider).rejectRequest(req.id);
      if (!ref.mounted) return null;
      state = state.copyWith(
        pending: state.pending
            .where((IncomingLinkRequest r) => r.id != req.id)
            .toList(growable: false),
      );
      return null;
    } on Object catch (e) {
      return e.toString().replaceFirst('Bad state: ', '');
    } finally {
      if (ref.mounted) state = state.copyWith(isBusy: false);
    }
  }
}

final NotifierProvider<IncomingLinkWatcher, IncomingLinkState>
incomingLinkWatcherProvider =
    NotifierProvider<IncomingLinkWatcher, IncomingLinkState>(
      IncomingLinkWatcher.new,
    );
