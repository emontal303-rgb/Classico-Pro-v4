import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum ConnectionStatusKind { checking, online, weak, offline }

class ConnectionSnapshot {
  const ConnectionSnapshot({
    required this.kind,
    required this.lastCheckedAt,
    this.latencyMs,
    this.transportLabel = 'غير محدد',
  });

  final ConnectionStatusKind kind;
  final DateTime lastCheckedAt;
  final int? latencyMs;
  final String transportLabel;

  String get arabicLabel => switch (kind) {
    ConnectionStatusKind.checking => 'جارٍ الفحص',
    ConnectionStatusKind.online => 'متصل',
    ConnectionStatusKind.weak => 'اتصال ضعيف',
    ConnectionStatusKind.offline => 'دون اتصال',
  };
}

/// Optional real latency probe injected by Sprint 4 when Supabase is configured.
/// Never synthesizes fake latency numbers.
typedef ConnectivityLatencyProbe = Future<int?> Function();

/// Truthful connectivity monitor backed by `connectivity_plus`.
class ConnectivityController extends Notifier<ConnectionSnapshot> {
  static const int weakThresholdMs = 900;

  ConnectivityController({
    Connectivity? connectivity,
    this._probe,
  }) : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;
  final ConnectivityLatencyProbe? _probe;
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  int _generation = 0;

  @override
  ConnectionSnapshot build() {
    ref.onDispose(() {
      _generation++;
      unawaited(_subscription?.cancel());
      _subscription = null;
    });
    _subscription = _connectivity.onConnectivityChanged.listen(
      (List<ConnectivityResult> results) {
        unawaited(_applyResults(results));
      },
      onError: (Object _) {
        _generation++;
        if (!ref.mounted) {
          return;
        }
        state = ConnectionSnapshot(
          kind: ConnectionStatusKind.offline,
          lastCheckedAt: DateTime.now().toUtc(),
          transportLabel: 'غير متاح',
        );
      },
    );
    unawaited(refresh());
    return ConnectionSnapshot(
      kind: ConnectionStatusKind.checking,
      lastCheckedAt: DateTime.now().toUtc(),
    );
  }

  Future<void> refresh() async {
    final int gen = ++_generation;
    try {
      final List<ConnectivityResult> results = await _connectivity
          .checkConnectivity();
      if (!ref.mounted || gen != _generation) {
        return;
      }
      await _applyResults(results, expectedGeneration: gen);
    } on Exception {
      if (!ref.mounted || gen != _generation) {
        return;
      }
      state = ConnectionSnapshot(
        kind: ConnectionStatusKind.offline,
        lastCheckedAt: DateTime.now().toUtc(),
        transportLabel: 'غير متاح',
      );
    }
  }

  Future<void> _applyResults(
    List<ConnectivityResult> results, {
    int? expectedGeneration,
  }) async {
    final int gen = expectedGeneration ?? ++_generation;
    final bool hasInterface =
        results.isNotEmpty &&
        !results.every((ConnectivityResult r) => r == ConnectivityResult.none);
    if (!hasInterface) {
      if (!ref.mounted || gen != _generation) {
        return;
      }
      state = ConnectionSnapshot(
        kind: ConnectionStatusKind.offline,
        lastCheckedAt: DateTime.now().toUtc(),
        transportLabel: 'غير متصل',
      );
      return;
    }

    final String transport = _describeTransport(results);
    int? latency;
    final ConnectivityLatencyProbe? probe = _probe;
    if (probe != null) {
      try {
        latency = await probe();
      } on Exception {
        latency = null;
      }
    }
    if (!ref.mounted || gen != _generation) {
      return;
    }
    final ConnectionStatusKind kind =
        latency != null && latency >= weakThresholdMs
        ? ConnectionStatusKind.weak
        : ConnectionStatusKind.online;

    state = ConnectionSnapshot(
      kind: kind,
      lastCheckedAt: DateTime.now().toUtc(),
      latencyMs: latency,
      transportLabel: transport,
    );
  }

  static String _describeTransport(List<ConnectivityResult> results) {
    if (results.contains(ConnectivityResult.ethernet)) {
      return 'إيثرنت';
    }
    if (results.contains(ConnectivityResult.wifi)) {
      return 'واي فاي';
    }
    if (results.contains(ConnectivityResult.mobile)) {
      return 'بيانات الهاتف';
    }
    if (results.contains(ConnectivityResult.vpn)) {
      return 'شبكة VPN';
    }
    if (results.contains(ConnectivityResult.bluetooth)) {
      return 'بلوتوث';
    }
    return 'اتصال نشط';
  }
}

final NotifierProvider<ConnectivityController, ConnectionSnapshot>
connectivityProvider =
    NotifierProvider<ConnectivityController, ConnectionSnapshot>(
      ConnectivityController.new,
    );
