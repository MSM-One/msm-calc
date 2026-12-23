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
4. **Publish the APKs before the manifest.** Create a GitHub Release on `MSM-One/msm-calc` tagged `v<version>` and upload the two phone APKs from `build/app/outputs/flutter-apk/`, renamed:
   - `app-arm64-v8a-release.apk` as `MSM-Calc-<version>-arm64.apk` (most phones)
   - `app-armeabi-v7a-release.apk` as `MSM-Calc-<version>-older-32bit.apk`

   Then put their links and checksums in `downloads` in `web/app_version.json`. Get the checksums with `sha256sum *.apk`, or `Get-FileHash *.apk` in PowerShell. Never replace a published APK without updating its checksum.
5. **Build the web app and deploy `build/web` to `gh-pages`**
   ```bash
   flutter build web --release --base-href /msm-calc/
   ```
   In Git Bash, prefix the command with `MSYS_NO_PATHCONV=1`, or it rewrites `/msm-calc/`. This deploy also publishes `app_version.json`, which is what starts prompting phones.
6. **Check the update page** at <https://msm-one.github.io/msm-calc/update/>: it should show the new version, and both links should download.

A web-only deploy needs just step 5, and must not announce a version whose APKs are not published; open tabs notice it without a version bump.

## `web/app_version.json`

```json
{
  "latest_version_code": 4,
  "latest_version_name": "1.0.3",
  "min_supported_version_code": 3,
  "apk_url": "https://msm-one.github.io/msm-calc/update/",
  "downloads": {
    "arm64-v8a": { "url": "https://.../MSM-Calc-1.0.3-arm64.apk", "sha256": "..." },
    "armeabi-v7a": { "url": "https://.../MSM-Calc-1.0.3-older-32bit.apk", "sha256": "..." }
  },
  "notes": "What changed",

  "version_code": 4004,
  "version_name": "1.0.3",
  "force_update": false,
  "release_notes": "What changed"
}
```

- `min_supported_version_code`: installed builds below this cannot continue until they update. It must not exceed `latest_version_code`.
- `apk_url`: the page **Update Now** opens in the browser. Keep it on the update page; one direct APK link cannot suit every phone.
- `downloads`: optional, by Android ABI. The update page links to these, and apps after 1.0.3 install them directly. An entry with a non-HTTPS link or a malformed `sha256` is ignored, and the app opens `apk_url` instead.
- The second block is for apps up to 1.0.2, which read those names. Keep it until nobody runs them. Their `version_code` must be **4000 + N**: they compare it directly with the split-APK code on the phone (`2003` on arm64), so a plain `4` would never prompt them. `force_update: true` blocks every older build.
- Do not use `version.json` for this. `flutter build web` generates that file and overwrites it.

## Update page

`web/update/index.html` is a static page, deployed with the web app to `/msm-calc/update/`. It reads `app_version.json` on every visit, so a release needs no page edits. If the manifest cannot be read, its buttons open the latest GitHub Release.

## Installing inside the app (after 1.0.3)

**Update Now** picks the `downloads` entry for the phone's main ABI, downloads it with a progress bar, checks the SHA-256, and opens the Android installer. If the phone has not allowed MSM Calc to install apps, the dialog leads to that setting first and continues when the user returns.

It opens `apk_url` in the browser instead when there is no entry for the phone, or the download, checksum or installer fails. Versions up to 1.0.3 always open `apk_url`.

The code is in `lib/services/apk_installer.dart`, `lib/widgets/update_dialog.dart` and `MainActivity.kt`.

## Version codes

`--split-per-abi` installs `+4` as `1004` (32-bit ARM), `2004` (arm64) or `4004` (x86_64). The app compares the base number, so `latest_version_code` and `min_supported_version_code` always hold the plain `4`.

Once staff have split APKs, keep shipping split APKs. A universal APK would be version `5`, which Android treats as a downgrade from `2004` and refuses to install.

## How the web check works

`web/flutter_bootstrap.js` holds an id that Flutter generates for each build. The page fetches the deployed copy, bypassing the browser cache, and compares ids. The page never reloads by itself.

Flutter's service worker is not used for this. Since it was deprecated, the generated worker only unregisters itself and reloads open tabs, which could wipe an entry in progress.

## Devices and stores

- Android asks once to allow **Install unknown apps**: for the browser when updating from the page, and for MSM Calc when updating inside the app.
- Set `AppUpdateConfig.enabled = false` in `lib/constants/app_update_config.dart` before submitting a Play Store build.
