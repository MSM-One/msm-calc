# Android Self-Update Guide (Direct APK Distribution)

MSM-Calc checks `https://msm-one.github.io/msm-calc/app_version.json` on Android startup (throttled to once every 6 hours) and via the manual **Check for Updates** menu tile. The update flow is a no-op on Web and non-Android targets.

## Release Checklist (`MSM-One/msm-calc`)

1. **Bump `version:` in `pubspec.yaml`**
   - Update `version: X.Y.Z+N` (e.g., `version: 1.0.3+4`), where the integer after `+` is Android's `versionCode`.
2. **Build the signed release APK**
   ```bash
   flutter build apk --release
   ```
   - Always sign release APKs with the **exact same keystore** as earlier builds, or Android will refuse the update.
3. **Upload `app-release.apk` to GitHub Releases FIRST**
   - Create a GitHub Release on `MSM-One/msm-calc` and upload `build/app/outputs/flutter-apk/app-release.apk` as `app-release.apk` **before** updating the manifest.
   - Verify `https://github.com/MSM-One/msm-calc/releases/latest/download/app-release.apk` resolves to the new binary.
4. **Update `web/app_version.json` and redeploy `gh-pages`**
   - Update `version_code`, `version_name`, and `release_notes` in `web/app_version.json` to match `pubspec.yaml`.
   - Rebuild and redeploy `gh-pages` so `https://msm-one.github.io/msm-calc/app_version.json` goes live.
5. **Staff device permission**
   - When downloading an update for the first time, staff must grant **"Install unknown apps"** permission for their browser once in Android Settings.
6. **Play Store builds**
   - Set `AppUpdateConfig.enabled = false` in `lib/constants/app_update_config.dart` before submitting any Play Store build.
