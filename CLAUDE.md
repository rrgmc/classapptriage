# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

Apps for the ClassApp (classapp.com.br) school-communication platform that split an inbox into Important and Routine messages. They talk to the undocumented GraphQL endpoint of the ClassApp web app (`https://web.classapp.com.br/graphql`).

- `android/`: native Android app (Kotlin, Compose, minSdk 26). See `android/README.md`.
- `apple/`: native Mac app (Swift, SwiftUI, macOS 26+), in development and not released. See `apple/README.md`, above all "Layout", and the plan `docs/plans/mac-app.md`. `apple/TriageKit` is the part without screens, which a later iOS app can share.
- iOS app: planned, not started yet.
- The API client, the rule engine and their specs (`docs/API.md`, `docs/TRIAGE.md`) live in [`rrgmc/classapp-lib`](https://github.com/rrgmc/classapp-lib). The Android app uses its libraries `classapp` and `classapp-triage` from JitPack; the Mac app uses its Swift products `ClassApp` and `ClassAppTriage`.

## Commands

```sh
# Needs JDK 17+ and Android SDK platform 35 (ANDROID_HOME or android/local.properties)
cd android && ./gradlew testDebugUnitTest lintDebug assembleDebug

# Needs macOS 26+ and Xcode 26+. Tests use invented data. Never try the app with a real login: start it with `--invented`, and with `--quiet` when the user need not see it, so that no window disturbs them.
cd apple && swift test --package-path TriageKit
cd apple && xcodebuild test -project ClassAppTriage.xcodeproj -scheme ClassAppTriage -derivedDataPath DerivedData
```

## Conventions

- This repository is **public**. Never commit credentials, tokens, release keystores or their passwords. Never commit personal data either: real names, account/entity/message ids, school names, e-mails, phones. Use placeholders in docs and tests. `android/debug.keystore` is intentionally committed (a shared debug-only key).
- Protocol and rule changes go into `classapp-lib` first, code and specs, then here by raising `classapp` in `android/gradle/libs.versions.toml`. Never copy the client or the rule engine back, so rules files stay interchangeable across platforms.
- Any API behavior discovered while working (value formats, undocumented fields, error quirks) goes into `docs/API.md` §10 of `classapp-lib`, marked live-verified or schema-only.
- Android: get the client from `AppContainer.client()`, which keeps one per session. Wrap calls that change something on the server in `runToEnd` (`data/Clients.kt`), since the client cancels the request of a canceled coroutine. User-visible strings live in `res/values/strings.xml` and `res/values-pt-rBR/strings.xml`; keep both updated.
- Mac: keep each feature in its folder in `apple/Mac`, with its own string catalog in `en` and `pt-BR`; the lists in `apple/Mac/App` get one line per feature. Change messages only through the queue of changes (`ChangeQueue`), never by calling the client from a view. Never fetch the content of an unread message ahead. Write nothing from a message to a log.

## CI

`.github/workflows/android.yml` is a custom CI and release (`custom: [ci, release]` in `.github/personal-rules.yml`). It runs test, lint and a debug build on pushes to `master`, pull requests and manual dispatch, skipping documentation-only changes; its `CI result` job sums up every job. Pushing a `v*` tag builds with `-PappVersion=<tag>` and publishes the release (a prerelease for `-rc.N`, notes from `CHANGELOG.md`) with the APK signed with the release key, from the repository secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD` (`release-apk` job). Still run the build locally before pushing.

## Versions and changelog

- The tag is the version: `versionName`/`versionCode` come from `-PappVersion` (`versionCode` = major·10000 + minor·100 + patch); never edit them. Release with `/personal-rules:release`.
- A change users would notice adds a fragment `changelog.d/<branch>.<type>.md` (see `changelog.d/README.md`); never edit `CHANGELOG.md` directly.
