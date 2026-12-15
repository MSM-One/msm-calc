# Android Self-Update Guide (Direct APK Distribution)

MSM-Calc checks an HTTPS JSON manifest on Android startup (throttled to once every 6 hours) and via the manual **Check for Updates** menu tile. The update flow is a no-op on Web and non-Android targets.

## Release Checklist

1. **Bump version in `pubspec.yaml`**
   - Update `version: <version_name>+<version_code>`, e.g. `version: 1.4.0+12`.
   - The integer after `+` is Android's `versionCode`, which is compared against `version_code` in the manifest.
2. **Build the release APK**
   ```bash
   flutter build apk --release
   ```
3. **Sign with the same keystore**
   - Always sign release APKs with the exact same upload/release keystore used for earlier builds. Android rejects updates signed by a different certificate.
4. **Upload APK first, then update `app_version.json`**
   - Upload `msm-calc-<version_name>.apk` to your HTTPS host first and confirm it downloads cleanly over HTTPS.
   - Update `app_version.json` with the matching `version_code`, `version_name`, `apk_url`, `force_update`, and `release_notes`. Never point `apk_url` to a file that is not uploaded yet.
5. **Staff device permission**
   - When downloading an update for the first time, staff must grant **"Install unknown apps"** permission for their mobile browser once in Android Settings.
6. **Play Store builds**
   - Before submitting a build to Google Play, set `AppUpdateConfig.enabled = false` in `lib/constants/app_update_config.dart`.
