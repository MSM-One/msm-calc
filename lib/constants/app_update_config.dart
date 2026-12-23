class AppUpdateConfig {
  static const manifestUrl =
      'https://msm-one.github.io/msm-calc/app_version.json'; // HTTPS only
  static const requestTimeout = Duration(seconds: 8);
  static const autoCheckInterval = Duration(hours: 6);

  /// Attempts per check when the connection drops, and the wait before the
  /// first retry (later waits grow by the same amount).
  static const maxAttempts = 4;
  static const retryDelay = Duration(milliseconds: 400);

  /// How often an open web tab looks for a new deploy, and the shortest gap
  /// between automatic checks when the tab is refocused repeatedly.
  static const webCheckInterval = Duration(minutes: 30);
  static const webMinCheckGap = Duration(minutes: 5);
  static const enabled = true; // flip off for any Play Store build
}
