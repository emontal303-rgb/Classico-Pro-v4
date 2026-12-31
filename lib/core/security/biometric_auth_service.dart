import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

class BiometricAuthState {
  const BiometricAuthState({
    this.isSupported = false,
    this.isEnabled = false,
    this.savedUserId,
    this.savedUserName,
    this.isBusy = false,
    this.errorMessage,
  });

  final bool isSupported;
  final bool isEnabled;
  final String? savedUserId;
  final String? savedUserName;
  final bool isBusy;
  final String? errorMessage;

  bool get canPromptLogin =>
      isSupported && isEnabled && savedUserId != null && savedUserId!.isNotEmpty;

  BiometricAuthState copyWith({
    bool? isSupported,
    bool? isEnabled,
    String? savedUserId,
    bool clearSavedUser = false,
    String? savedUserName,
    bool? isBusy,
    String? errorMessage,
    bool clearError = false,
  }) => BiometricAuthState(
    isSupported: isSupported ?? this.isSupported,
    isEnabled: isEnabled ?? this.isEnabled,
    savedUserId: clearSavedUser ? null : (savedUserId ?? this.savedUserId),
    savedUserName: clearSavedUser ? null : (savedUserName ?? this.savedUserName),
    isBusy: isBusy ?? this.isBusy,
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
  );
}

/// Android hardware biometric login controller backed by `local_auth 3.x`
/// and `FlutterSecureStorage` (zero plaintext passwords stored).
class BiometricAuthController extends Notifier<BiometricAuthState> {
  static const String _kEnabled = 'cp_biometric_enabled';
  static const String _kUserId = 'cp_biometric_user_id';
  static const String _kUserName = 'cp_biometric_user_name';

  final LocalAuthentication _localAuth = LocalAuthentication();
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  @override
  BiometricAuthState build() => const BiometricAuthState();

  bool get _isAndroidNative => !kIsWeb && Platform.isAndroid;

  Future<void> hydrate() async {
    if (!_isAndroidNative) {
      state = const BiometricAuthState();
      return;
    }
    try {
      final bool canCheck = await _localAuth.canCheckBiometrics;
      final bool deviceSupported = await _localAuth.isDeviceSupported();
      final bool supported = canCheck && deviceSupported;
      final String? enabledRaw = await _storage.read(key: _kEnabled);
      final String? userId = await _storage.read(key: _kUserId);
      final String? userName = await _storage.read(key: _kUserName);
      if (!ref.mounted) return;
      state = state.copyWith(
        isSupported: supported,
        isEnabled: supported && enabledRaw == 'true',
        savedUserId: userId,
        savedUserName: userName,
        clearError: true,
      );
    } on Exception catch (e) {
      debugPrint('BiometricAuthController hydrate skipped: $e');
      if (ref.mounted) {
        state = state.copyWith(isSupported: false, isEnabled: false);
      }
    }
  }

  /// Verifies the user's fingerprint FIRST before enabling biometric login.
  Future<String?> setEnabled({
    required bool enable,
    required String userId,
    required String userName,
  }) async {
    if (!enable) {
      await _storage.write(key: _kEnabled, value: 'false');
      await _storage.delete(key: _kUserId);
      await _storage.delete(key: _kUserName);
      if (ref.mounted) {
        state = state.copyWith(
          isEnabled: false,
          clearSavedUser: true,
          clearError: true,
        );
      }
      return null;
    }
    if (!_isAndroidNative || !state.isSupported) {
      return 'البصمة غير مدعومة أو غير مُفعّلة في إعدادات هذا الهاتف.';
    }
    final bool verified = await authenticate(
      reason: 'تحقّق من بصمتك لتفعيل الدخول السريع إلى Classico Pro',
    );
    if (!verified) {
      return 'تعذر التحقق من البصمة. لم يتم تفعيل الميزة.';
    }
    await _storage.write(key: _kEnabled, value: 'true');
    await _storage.write(key: _kUserId, value: userId);
    await _storage.write(key: _kUserName, value: userName);
    if (ref.mounted) {
      state = state.copyWith(
        isEnabled: true,
        savedUserId: userId,
        savedUserName: userName,
        clearError: true,
      );
    }
    return null;
  }

  Future<bool> authenticate({
    String reason = 'ضع إصبعك على مستشعر البصمة للدخول إلى Classico Pro',
  }) async {
    if (!_isAndroidNative) return false;
    if (state.isBusy) return false;
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final bool ok = await _localAuth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
      if (ref.mounted) {
        state = state.copyWith(
          isBusy: false,
          errorMessage: ok ? null : 'لم يتم التعرف على البصمة. حاول مرة أخرى.',
        );
      }
      return ok;
    } on Exception catch (e) {
      debugPrint('BiometricAuthController authenticate skipped: $e');
      if (ref.mounted) {
        state = state.copyWith(
          isBusy: false,
          errorMessage: 'تعذر استخدام البصمة حالياً. يمكنك الدخول بكلمة المرور أو PIN.',
        );
      }
      return false;
    }
  }
}

final NotifierProvider<BiometricAuthController, BiometricAuthState>
biometricAuthProvider =
    NotifierProvider<BiometricAuthController, BiometricAuthState>(
      BiometricAuthController.new,
    );
