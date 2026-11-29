# Lifelog app

One app for Android and macOS. It records device telemetry and your own reports, and uploads
them to the `crsphy-lifelog` folder in Google Drive.

## Structure

| Part | Language | Job |
|---|---|---|
| `core/` at the repository root | Rust | Event format, local store, Google sign-in, Drive upload. The pipeline uses the same crate. |
| `rust/` | Rust | The functions that the app calls, in `src/api/lifelog.rs`. |
| `lib/` | Dart, Flutter | The interface, and the sampling timers. Calls Rust through flutter_rust_bridge. |
| `android/`, `macos/` | Kotlin, Swift | Operating system values: Android usage events, macOS idle time and system events. |
| `rust_builder/` | | Generated. Builds `rust/` into the app with cargokit. |

After a change to `rust/src/api/`, generate the Dart bindings again:

```bash
flutter_rust_bridge_codegen generate
```

## What it records

| Source | Signal | Android | macOS |
|---|---|---|---|
| `device` | `screen_on`, `screen_off`, `locked`, `unlocked` | Usage statistics, pulled each 5 minutes and on open | System notifications |
| `device` | `system_sleep`, `system_wake` | | System notifications |
| `device` | `idle_seconds` | | Each minute |
| `device` | `battery_level`, `battery_state` | Each 5 minutes | Each 5 minutes |
| `device` | `network` | Each 5 minutes and on change | Each 5 minutes and on change |
| `device` | `app_start`, `app_resumed` | Yes | Yes |
| `narration` | `audio`, with an `.m4a` file | Microphone button | Microphone button |
| `note` | `text` | Text field | Text field |

The event format is `contracts/event.schema.json` at the repository root. Files are stored as
`raw/<device ID>/<source>/<UTC date>/events.jsonl`, locally and in Drive.

## Setup in Google Cloud

1. Enable the Google Drive API.
2. On the OAuth consent screen, add the scope `https://www.googleapis.com/auth/drive` and set the
   publishing status to **In production**. In "Testing" status, the sign-in expires after 7 days.
   Google shows an "unverified app" warning at sign-in; choose Advanced, then continue.
3. Create one OAuth client of type **Desktop app**. Both platforms use it: the app opens the
   browser and receives the answer on a local port.
4. In the GitHub repository, add the secrets `GOOGLE_CLIENT_ID` and `GOOGLE_CLIENT_SECRET`.

## Android signing

Updates install only when each build has the same signing key. Create the key one time:

```bash
keytool -genkeypair -v -keystore release.jks -alias lifelog -keyalg RSA -keysize 4096 -validity 10000
```

Add these GitHub secrets: `ANDROID_KEYSTORE_BASE64` (output of `base64 -i release.jks`),
`ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. Keep `release.jks` in
your password manager. Without these secrets, CI signs with a temporary debug key.

## First start

- **Android:** allow usage access when the app asks. It is needed for the active time.
- **macOS:** the app is not signed by Apple. At the first start, right-click the app, then Open.
  Turn on "Start at login" in the app.

## Build

CI builds both apps on each push to `main` (`.github/workflows/apps.yml`). The builds are
attached to the workflow run as artifacts. Local build:

```bash
flutter build apk --release --dart-define=GOOGLE_CLIENT_ID=... --dart-define=GOOGLE_CLIENT_SECRET=...
```
