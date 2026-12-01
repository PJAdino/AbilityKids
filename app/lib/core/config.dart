/// Build-time settings. Pass with --dart-define, e.g.
///   flutter build apk --release --dart-define=API_BASE_URL=http://192.168.1.20:8080
abstract final class AppConfig {
  /// Default suits the Android emulator (10.0.2.2 = the host PC).
  static const apiBaseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:8080');

  /// Must match the backend's CONSENT_NOTICE_VERSION; bump both when the notice changes.
  static const consentNoticeVersion = '2026-12-01';
}
