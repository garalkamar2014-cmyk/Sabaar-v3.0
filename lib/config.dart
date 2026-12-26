/// The only two values to fill in after you set up Google and Cloudflare (see backend/SETUP.md).
/// Both are public identifiers, not secrets.
class AppConfig {
  /// e.g. https://sabaar.your-name.workers.dev   (no slash at the end)
  static const String workerUrl = '';

  /// The WEB application client ID from Google Cloud (ends with .apps.googleusercontent.com)
  static const String googleWebClientId = '';

  static bool get hosted => workerUrl.isNotEmpty;
  static bool get googleReady => googleWebClientId.isNotEmpty;
}
