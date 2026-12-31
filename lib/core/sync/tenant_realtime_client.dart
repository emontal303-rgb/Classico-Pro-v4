import 'dart:async';

import 'package:classico_pro/core/config/app_config.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Allowed broadcast signal events on private `tenant:<tenant_id>` channels.
/// Payloads are strictly lightweight signals — ZERO PII, phone numbers, names,
/// or financial amounts ever travel over Realtime!
enum TenantSignalType {
  dataChanged,
  permissionsUpdated,
  deviceRevoked,
  licenseStatusChanged;

  String toWire() => switch (this) {
    TenantSignalType.dataChanged => 'data_changed',
    TenantSignalType.permissionsUpdated => 'permissions_updated',
    TenantSignalType.deviceRevoked => 'device_revoked',
    TenantSignalType.licenseStatusChanged => 'license_status_changed',
  };

  static TenantSignalType fromWire(String? raw) => switch (raw) {
    'permissions_updated' => TenantSignalType.permissionsUpdated,
    'device_revoked' => TenantSignalType.deviceRevoked,
    'license_status_changed' => TenantSignalType.licenseStatusChanged,
    _ => TenantSignalType.dataChanged,
  };
}

class TenantRealtimeSignal {
  const TenantRealtimeSignal({
    required this.type,
    required this.tenantId,
    this.table,
    this.targetDeviceSerial,
    this.updatedAtUtc,
  });

  final TenantSignalType type;
  final String tenantId;
  final String? table;
  final String? targetDeviceSerial;
  final DateTime? updatedAtUtc;

  /// Builds a strict PII-free broadcast payload (allowlisted keys only!).
  Map<String, dynamic> toSignalPayload() => <String, dynamic>{
    'type': type.toWire(),
    'tenant_id': tenantId,
    if (table != null) 'table': table,
    if (targetDeviceSerial != null) 'target_device_serial': targetDeviceSerial,
    'updated_at': (updatedAtUtc ?? DateTime.now().toUtc()).toIso8601String(),
  };

  /// Strict PII-free allowlist keys permitted on tenant broadcasts.
  static const Set<String> allowedPayloadKeys = <String>{
    'type',
    'tenant_id',
    'table',
    'target_device_serial',
    'updated_at',
  };
}

/// Abstract Realtime transport enabling deterministic Cross-Tree Isolation tests.
abstract interface class TenantRealtimeTransport {
  String? get subscribedTopic;
  bool get isConnected;

  Stream<TenantRealtimeSignal> get signals;

  Future<void> connect({
    required String tenantId,
    required String accessToken,
  });

  Future<void> updateAccessToken(String accessToken);

  Future<void> broadcastSignal(TenantRealtimeSignal signal);

  Future<void> disconnect();
}

/// Production private-channel Realtime client using `realtime_client 2.13.2`.
///
/// Subscribes strictly to `tenant:<tenant_id>` with
/// `RealtimeChannelConfig(private: true, self: false)`.
class SupabaseTenantRealtimeTransport implements TenantRealtimeTransport {
  SupabaseTenantRealtimeTransport({
    required this._accessTokenProvider,
    this.onConnectionChanged,
  });

  static const String _eventName = 'tenant_signal';

  final Future<String?> Function() _accessTokenProvider;
  final void Function(bool connected)? onConnectionChanged;
  final StreamController<TenantRealtimeSignal> _signals =
      StreamController<TenantRealtimeSignal>.broadcast();

  RealtimeClient? _client;
  RealtimeChannel? _channel;
  String? _tenantId;
  String? _subscribedTopic;
  bool _connected = false;

  @override
  String? get subscribedTopic => _subscribedTopic;

  @override
  bool get isConnected => _connected;

  @override
  Stream<TenantRealtimeSignal> get signals => _signals.stream;

  @override
  Future<void> connect({
    required String tenantId,
    required String accessToken,
  }) async {
    if (!AppConfig.isCloudConfigured) return;
    final String cleanTenant = tenantId.trim();
    if (cleanTenant.isEmpty) return;

    await disconnect();

    final String wsBase = _toRealtimeEndpoint(AppConfig.supabaseUrl);
    final String topic = 'tenant:$cleanTenant';
    final RealtimeClient client = RealtimeClient(
      wsBase,
      params: <String, String>{'apikey': AppConfig.supabaseAnonKey},
      headers: <String, String>{
        'apikey': AppConfig.supabaseAnonKey,
        'Authorization': 'Bearer $accessToken',
      },
      customAccessToken: _accessTokenProvider,
    );
    await client.setAuth(accessToken);

    final RealtimeChannel channel = client.channel(
      topic,
      const RealtimeChannelConfig(private: true, self: false),
    );

    channel.onBroadcast(
      event: _eventName,
      callback: (Map<String, dynamic> payload) {
        final String? payloadTenant = payload['tenant_id']?.toString().trim();
        // Defense-in-depth: strictly drop any cross-tree signal!
        if (payloadTenant != null && payloadTenant != cleanTenant) {
          return;
        }
        final TenantRealtimeSignal signal = TenantRealtimeSignal(
          type: TenantSignalType.fromWire(payload['type']?.toString()),
          tenantId: cleanTenant,
          table: payload['table']?.toString(),
          targetDeviceSerial: payload['target_device_serial']?.toString(),
          updatedAtUtc: payload['updated_at'] is String
              ? DateTime.tryParse(payload['updated_at'] as String)?.toUtc()
              : null,
        );
        if (!_signals.isClosed) {
          _signals.add(signal);
        }
      },
    );

    _client = client;
    _channel = channel;
    _tenantId = cleanTenant;
    _subscribedTopic = topic;

    channel.subscribe((RealtimeSubscribeStatus status, Object? _) {
      final bool next = status == RealtimeSubscribeStatus.subscribed;
      if (_connected != next) {
        _connected = next;
        onConnectionChanged?.call(next);
      }
    });
  }

  @override
  Future<void> updateAccessToken(String accessToken) async {
    await _client?.setAuth(accessToken);
  }

  @override
  Future<void> broadcastSignal(TenantRealtimeSignal signal) async {
    final RealtimeChannel? ch = _channel;
    final String? tid = _tenantId;
    if (ch == null || tid == null || signal.tenantId != tid || !_connected) {
      return;
    }
    await ch.sendBroadcastMessage(
      event: _eventName,
      payload: signal.toSignalPayload(),
    );
  }

  @override
  Future<void> disconnect() async {
    final bool wasConnected = _connected;
    _connected = false;
    if (wasConnected) {
      onConnectionChanged?.call(false);
    }
    final RealtimeClient? client = _client;
    final RealtimeChannel? channel = _channel;
    _client = null;
    _channel = null;
    _tenantId = null;
    _subscribedTopic = null;

    if (client != null && channel != null) {
      await client.removeChannel(channel);
    }
    unawaited(client?.disconnect());
  }

  void dispose() {
    unawaited(disconnect());
    unawaited(_signals.close());
  }

  static String _toRealtimeEndpoint(String httpUrl) {
    final String trimmed = httpUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (trimmed.startsWith('https://')) {
      return 'wss://${trimmed.substring(8)}/realtime/v1';
    }
    if (trimmed.startsWith('http://')) {
      return 'ws://${trimmed.substring(7)}/realtime/v1';
    }
    return '$trimmed/realtime/v1';
  }
}
