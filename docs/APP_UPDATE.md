# App Updates (Web and Direct APK)

| | Web (`https://msm-one.github.io/msm-calc/`) | Android (sideloaded APK) |
|---|---|---|
| Detects | Any new `gh-pages` deploy, by build id | `latest_version_code` in `app_version.json` |
| Checks | Every 30 minutes, on returning to the tab, and manually | On startup (at most every 6 hours; a failed check does not count) and manually |
| Shows | "Update available" banner with **Later** / **Reload** | Dialog with **Later** / **Update Now**; no **Later** when blocking |
| Offline | Automatic checks stay silent; manual ones say so | Same. A blocking update cannot be enforced offline |

The manual check is **Check for Updates** in the menu and the About dialog.

## Release checklist

1. **Bump `version:` in `pubspec.yaml`**, e.g. `1.0.3+4`. The number after `+` must go up on every Android release and stay **below 1000** (see "Version codes").
2. **Update `web/app_version.json`** (fields below). `test/update_channels_test.dart` fails if it does not match `pubspec.yaml`.
3. **Build the APKs**
   ```bash
   flutter build apk --release --split-per-abi
   ```
   Releases are signed with `android/app/debug.keystore`, which is git-ignored. **Back that file up**: without it, no update will install over the existing app. Copy it into any other checkout before building there.
4. **Publish the APKs before the manifest.** Create a GitHub Release on `MSM-One/msm-calc` and upload the files from `build/app/outputs/flutter-apk/`. Most phones need `app-arm64-v8a-release.apk`; old 32-bit ones need `app-armeabi-v7a-release.apk`.
5. **Build the web app and deploy `build/web` to `gh-pages`**
   ```bash
   flutter build web --release --base-href /msm-calc/
   ```
   In Git Bash, prefix the command with `MSYS_NO_PATHCONV=1`, or it rewrites `/msm-calc/`. This deploy also publishes `app_version.json`, which is what starts prompting phones.

A web-only deploy needs just step 5; open tabs notice it without a version bump.

## `web/app_version.json`

```json
{
  "latest_version_code": 4,
  "latest_version_name": "1.0.3",
  "min_supported_version_code": 3,
  "apk_url": "https://github.com/MSM-One/msm-calc/releases/latest",
  "notes": "What changed",

  "version_code": 4004,
  "version_name": "1.0.3",
  "force_update": false,
  "release_notes": "What changed"
}
```

- `min_supported_version_code`: installed builds below this cannot continue until they update. It must not exceed `latest_version_code`.
- `apk_url`: an HTTPS release page or APK link. Use the release page with split APKs, since one link cannot suit every phone.
- The second block is for apps up to 1.0.2, which read those names. Keep it until nobody runs them. Their `version_code` must be **4000 + N**: they compare it directly with the split-APK code on the phone (`2003` on arm64), so a plain `4` would never prompt them. `force_update: true` blocks every older build.
- Do not use `version.json` for this. `flutter build web` generates that file and overwrites it.

## Version codes

`--split-per-abi` installs `+4` as `1004` (32-bit ARM), `2004` (arm64) or `4004` (x86_64). The app compares the base number, so `latest_version_code` and `min_supported_version_code` always hold the plain `4`.

Once staff have split APKs, keep shipping split APKs. A universal APK would be version `5`, which Android treats as a downgrade from `2004` and refuses to install.

## How the web check works

`web/flutter_bootstrap.js` holds an id that Flutter generates for each build. The page fetches the deployed copy, bypassing the browser cache, and compares ids. The page never reloads by itself.

Flutter's service worker is not used for this. Since it was deprecated, the generated worker only unregisters itself and reloads open tabs, which could wipe an entry in progress.

## Devices and stores

- The first time staff download an update, Android asks them to allow **Install unknown apps** for their browser.
- Set `AppUpdateConfig.enabled = false` in `lib/constants/app_update_config.dart` before submitting a Play Store build.
