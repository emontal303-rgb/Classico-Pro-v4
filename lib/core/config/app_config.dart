/// Build-time & public cryptographic configuration for Classico Pro v4.
///
/// Zero secrets live here:
/// - [supabaseUrl] and [supabaseAnonKey] are supplied strictly via
///   `--dart-define` (or `.env` loaded by CI).
/// - [ed25519PublicKeyHex] is the **PUBLIC** verification key ONLY (safe to
///   ship in EXE/APK). The private signing key stays strictly inside the
///   gitignored local `keygen_portal/` directory.
abstract final class AppConfig {
  static const String appName = 'Classico Pro';
  static const String appVersion = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: '1.0.10',
  );

  /// Optional GitHub Releases `latest.json` endpoint passed via `--dart-define`.
  static const String updateManifestUrl = String.fromEnvironment(
    'UPDATE_MANIFEST_URL',
  );

  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
  );

  /// Brand-new independent Classico Pro v4 Ed25519 public key (32 bytes hex).
  static const String ed25519PublicKeyHex =
      'bd5c3b8a6169227a60d82caaed1db59e95cba3a63836a56c5969182b8e29c577';

  static const String licensePrefix = 'CP1';
  static const int trialDays = 7;
  static const int defaultMaxDevices = 10;

  /// Tolerated clock drift (matches legacy 75-minute DST/NTP tolerance).
  static const Duration clockTamperGrace = Duration(minutes: 75);

  /// Short-lived server JWT refresh window before expiry.
  static const Duration sessionRefreshMargin = Duration(seconds: 90);

  static bool get isCloudConfigured {
    final String url = supabaseUrl.trim();
    if (url.isEmpty || supabaseAnonKey.trim().isEmpty) return false;
    final Uri? uri = Uri.tryParse(url);
    if (uri == null || !uri.hasAuthority) return false;
    if (uri.scheme == 'https') return true;
    return uri.scheme == 'http' &&
        (uri.host == 'localhost' || uri.host == '127.0.0.1');
  }
}
