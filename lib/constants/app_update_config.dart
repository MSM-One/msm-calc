class AppUpdateConfig {
  static const manifestUrl =
      'https://msm-one.github.io/msm-calc/app_version.json'; // HTTPS only
  static const requestTimeout = Duration(seconds: 8);
  static const autoCheckInterval = Duration(hours: 6);
  static const enabled = true; // flip off for any Play Store build
}
