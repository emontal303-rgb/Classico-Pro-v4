import 'package:classico_pro/core/config/app_config.dart';
import 'package:classico_pro/core/security/device_session_auth_service.dart';
import 'package:classico_pro/core/security/hardware_id_service.dart';
import 'package:classico_pro/core/security/license_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Consent-based multi-device link request handshake.
///
/// Subordinate devices discover, approve, and reject requests exclusively
/// through `device-exchange-token` using their Ed25519 possession proof —
/// zero open `anon` table access and zero `USING (TRUE)` RLS policies!
class DeviceLinkRequestService {
  DeviceLinkRequestService({
    required this.authService,
    required this.hardwareIdService,
  });

  final DeviceSessionAuthService authService;
  final HardwareIdService hardwareIdService;

  Future<List<IncomingLinkRequest>> fetchIncomingRequests() async {
    if (!AppConfig.isCloudConfigured) return const <IncomingLinkRequest>[];
    final String serial =
        HardwareIdService.normalize(await hardwareIdService.getDeviceSerial());
    final int ts = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    final String pubHex = await authService.getDevicePublicKeyHex();
    final String sig =
        await authService.signProofMessage('fetch_pending_links|$serial|$ts');
    final Map<String, dynamic> response = await authService.callExchangeFunction(
      <String, dynamic>{
        'action': 'fetch_pending_links',
        'device_serial': serial,
        'device_public_key': pubHex,
        'timestamp': ts,
        'signature': sig,
      },
    );
    final Object? rawList = response['requests'];
    if (rawList is! List) return const <IncomingLinkRequest>[];
    return rawList
        .whereType<Map<dynamic, dynamic>>()
        .map(
          (Map<dynamic, dynamic> row) =>
              IncomingLinkRequest.fromJson(Map<String, dynamic>.from(row)),
        )
        .where((IncomingLinkRequest req) => req.id.isNotEmpty)
        .toList(growable: false);
  }

  /// Approves a pending link request and exchanges an authenticated linked JWT.
  Future<DeviceSessionToken> approveRequest(String requestId) async {
    final String serial =
        HardwareIdService.normalize(await hardwareIdService.getDeviceSerial());
    final int ts = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    final String pubHex = await authService.getDevicePublicKeyHex();
    final String sig = await authService.signProofMessage(
      'approve_link|$requestId|$serial|$ts',
    );
    await authService.callExchangeFunction(<String, dynamic>{
      'action': 'approve_link',
      'request_id': requestId,
      'device_serial': serial,
      'device_public_key': pubHex,
      'timestamp': ts,
      'signature': sig,
    });
    return authService.exchangeLinked(deviceSerial: serial);
  }

  /// Rejects a pending link request without touching any local data.
  Future<void> rejectRequest(String requestId) async {
    final String serial =
        HardwareIdService.normalize(await hardwareIdService.getDeviceSerial());
    final int ts = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    final String pubHex = await authService.getDevicePublicKeyHex();
    final String sig = await authService.signProofMessage(
      'reject_link|$requestId|$serial|$ts',
    );
    await authService.callExchangeFunction(<String, dynamic>{
      'action': 'reject_link',
      'request_id': requestId,
      'device_serial': serial,
      'device_public_key': pubHex,
      'timestamp': ts,
      'signature': sig,
    });
  }
}

final Provider<DeviceLinkRequestService> deviceLinkRequestServiceProvider =
    Provider<DeviceLinkRequestService>(
      (Ref ref) => DeviceLinkRequestService(
        authService: ref.watch(deviceSessionAuthProvider),
        hardwareIdService: ref.watch(hardwareIdServiceProvider),
      ),
    );
