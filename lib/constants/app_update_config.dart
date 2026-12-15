class AppUpdateConfig {
  // TODO: Replace <host> with the actual HTTPS domain hosting app_version.json.
  static const manifestUrl = 'https://<host>/app_version.json'; // HTTPS only
  static const requestTimeout = Duration(seconds: 8);
  static const autoCheckInterval = Duration(hours: 6);
  static const enabled = true; // flip off for any Play Store build
}
