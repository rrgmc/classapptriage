# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

**Triage for ClassApp** (*Triagem para ClassApp* in Portuguese): apps for the ClassApp (classapp.com.br) school-communication platform that split an inbox into Important and Routine messages. They talk to the undocumented GraphQL endpoint of the ClassApp web app (`https://web.classapp.com.br/graphql`).

- `android/`: native Android app (Kotlin, Compose, minSdk 26). See `android/README.md`.
- `apple/`: native Mac app (Swift, SwiftUI, macOS 26+). See `apple/README.md`, above all "Layout", and the plan `docs/plans/mac-app.md`. `apple/TriageKit` is the part without screens, and `apple/Shared` the screens' code that the Mac and the iPhone app share.
- `apple/iOS/`: native iPhone and iPad app (Swift, SwiftUI, iOS 17+), in development, and in releases only as an `.ipa` file without a signature. "The iPhone app" means it on both. See the plan `docs/plans/ios-app.md` for what is done, and "The iPhone app" and "Code for both apps" in `apple/README.md`.
- The API client, the rule engine and their specs (`docs/API.md`, `docs/TRIAGE.md`) live in [`rrgmc/classapp-lib`](https://github.com/rrgmc/classapp-lib). The Android app uses its libraries `classapp` and `classapp-triage` from JitPack; the apps in `apple/` use its Swift products `ClassApp` and `ClassAppTriage`.

## Commands

```sh
# Needs JDK 17+ and Android SDK platform 36 (ANDROID_HOME or android/local.properties)
cd android && ./gradlew testDebugUnitTest lintDebug assembleDebug

# Needs macOS 26+ and Xcode 26+. Tests use invented data. Never try the app with a real login: start it with `--invented`, and with `--quiet` when the user need not see it, so that no window disturbs them.
cd apple && swift test --package-path TriageKit
cd apple && xcodebuild test -project ClassAppTriage.xcodeproj -scheme ClassAppTriage -derivedDataPath DerivedData
# The iPhone app and, in the same simulator, TriageKit. Use a simulator that you have and no other session uses.
cd apple && xcodebuild test -project ClassAppTriage.xcodeproj -scheme ClassAppTriageiOS -derivedDataPath DerivedData -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

## Conventions

- This repository is **public**. Never commit credentials, tokens, release keystores or their passwords. Never commit personal data either: real names, account/entity/message ids, school names, e-mails, phones. Use placeholders in docs and tests. `android/debug.keystore` is intentionally committed (a shared debug-only key).
- Protocol and rule changes go into `classapp-lib` first, code and specs, then here by raising `classapp` in `android/gradle/libs.versions.toml`. Never copy the client or the rule engine back, so rules files stay interchangeable across platforms.
- Any API behavior discovered while working (value formats, undocumented fields, error quirks) goes into `docs/API.md` §10 of `classapp-lib`, marked live-verified or schema-only.
- Android: get the client from `AppContainer.client()`, which keeps one per session. Wrap calls that change something on the server in `runToEnd` (`data/Clients.kt`), since the client cancels the request of a canceled coroutine. User-visible strings live in `res/values/strings.xml` and `res/values-pt-rBR/strings.xml`; keep both updated.
- Demo: all apps have a demo with invented messages, which *Try the demo* on the sign-in opens. They read the same file, `apple/TriageKit/Sources/InventedClassApp/Resources/demo/content.json`; change it with all apps in mind. The demo must never connect to anything, and never touch the session, settings or rules of the real app. A new server operation needs an answer in `InventedAnswers.swift` and in `android/.../demo/DemoServer.kt`. Keep the link to the demo small.
- Privacy policy: `docs/privacy.html` and `docs/privacy-pt-BR.html` are public on GitHub Pages, and all the apps link them. Change both pages, with their date, whenever the app stores or sends something else.
- Licenses: a new library of the Mac or the iPhone app needs a line in `apple/Shared/About/Licenses.swift`. On Android a plugin collects them; `ui/about/Licenses.kt` has those that it misses.
- Mac: keep each feature in its folder in `apple/Mac`, with its own string catalog in `en` and `pt-BR`; the lists in `apple/Mac/App` get one line per feature. Change messages only through the queue of changes (`ChangeQueue`), never by calling the client from a view. Never fetch the content of an unread message ahead. Write nothing from a message to a log.
- iPhone: the same rules as for the Mac, in `apple/iOS`; the lists are in `App/MainTabs.swift`, `App/MainColumns.swift` (for a window as large as an iPad), `App/AppModel.swift` and `Settings/SettingsSheet.swift`. Code that both apps need moves to `apple/Shared`, in a commit that changes nothing in the Mac app. Changes there and in `TriageKit` must pass the tests of both apps. What came after iOS 17 needs `if #available`, best in `App/OlderSystems.swift`, and newer SF Symbols show nothing there: see "iOS 17" in `apple/README.md`. Changelog fragments start with "iPhone:".

## The app's name

The visible name may have to change again, because a store can refuse it. Keep it in these places only, and take it from them elsewhere (`app_name` on Android, `.App.appName` and `$(APP_NAME)` on the Mac and the iPhone):

- Android: `app_name` in `res/values*/strings.xml`, in `src/main` and in `src/debug`.
- Mac: `APP_NAME` in `apple/Config/Project.xcconfig`, which also names the app's file; `CFBundleDisplayName` and `CFBundleName` in `apple/Mac/App/InfoPlist.xcstrings` and, for debug builds, `apple/Mac/Invented/InfoPlist.xcstrings`; and the name of the `.app` file in `project.pbxproj` and `ClassAppTriage.xcscheme`.
- iPhone: the same `APP_NAME`; `APP_SHORT_NAME` in `apple/Config/iOS.xcconfig`, the name under the icon; `CFBundleDisplayName` (short) and `CFBundleName` (long) in `apple/iOS/App/InfoPlist.xcstrings` and, for debug builds, `apple/iOS/Invented/InfoPlist.xcstrings`; and the name of the `.app` file in `project.pbxproj` and `ClassAppTriageiOS.xcscheme`.
- Documents: the titles of the three `README.md` files and of the two plans in `docs/plans`, the picture's text in `README.md`, the debug names in `android/README.md` and `apple/README.md`, the two paths of the `.app` file in `apple/README.md`, the privacy policy `docs/privacy*.html`, the store texts and pictures in `apple/app-store/` and `android/play/` (`make-graphics.sh` and the two `screenshots` scripts make the pictures again), and "Overview" above.

Never rename what installed copies depend on: the package name and bundle ID `com.rrgmc.classapptriage`, code names, this repository, and the release files `classapptriage-v*.apk`, `ClassAppTriage-*-mac.dmg` and `ClassAppTriage-*-ios.ipa`.

Reserve names without "ClassApp": *School Message Triage* / *Triagem de Recados*, and *Inbox Sieve* / *Peneira de Recados*.

The app is unofficial, and all apps say so in the sign-in and in About. Never write that ClassApp approved, knows about or supports it. The icon has a shape and colors of its own. Never use a speech bubble with a colored crescent, which is ClassApp's mark.

## CI

`.github/workflows/ci.yml` is a custom CI and release (`custom: [ci, release]` in `.github/personal-rules.yml`) for all the apps. It runs on pushes to `master`, pull requests, `v*` tags and manual dispatch. Its `CI result` job sums up every job. Still run the tests locally before pushing.

- A change in `android/` runs only the Android job: test, lint and a debug build. A change in `apple/Mac`, `apple/MacTests` or `apple/package.sh` runs only the Mac jobs on `macos-26`: the two test commands, and `apple/package.sh` signed ad hoc. A change in `apple/iOS`, `apple/iOSTests` or `apple/package-ios.sh` runs only `ios-test`, also on `macos-26`: the tests of the iPhone app and of `TriageKit` in an iPhone simulator with iOS 26, the tests of the columns on an iPad, and `apple/package-ios.sh`. Any other change in `apple/` runs the jobs of both. A change of the demo's messages, or outside these folders, such as to the workflow, runs everything. Documentation and the store folders (`android/play`, `apple/app-store`) run nothing.
- `DEVELOPER_DIR` in the workflow names the Xcode version of the runner image.
- A `v*` tag runs all of it, then publishes ONE release with all the apps: a prerelease for `-rc.N`, notes from `CHANGELOG.md`.
- Each release attaches `update.json`, which the Android and the Mac app read once a day from the latest release to tell about a newer version (`update-check` of [`personal-ai-shared`](https://github.com/RangelReale/personal-ai-shared), in `android/.../updates` and `apple/TriageKit/Sources/TriageKit/Updates`). It finds the Android and Mac files by their names, so keep the endings `.apk` and `-mac.dmg`. A build with a version `0.0.0` never checks, nor does an Android copy that Google Play installed (`InstallSource`).
- `release-apk` builds the APK with `-PappVersion=<tag>` and signs it with the release key, from the repository secrets `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS` and `ANDROID_KEY_PASSWORD`.
- `release-bundle` builds the same version as an `.aab` for Google Play, and `android/check-bundle.sh` fails when its key is not that of the APK. `update.json` ignores it.
- `ios-test` also packages the iPhone app for a tag, after its tests. The `.ipa` has no signature and needs no secrets; the app itself never reads `update.json`.
- `mac-release` builds, signs and notarizes the Mac app with `apple/package.sh`, from the repository secrets `MACOS_CERTIFICATE_P12`, `MACOS_CERTIFICATE_PASSWORD`, `NOTARY_API_KEY`, `NOTARY_API_KEY_ID` and `NOTARY_API_ISSUER` (see `apple/README.md`). With none of them, the release has no Mac app and the run shows a warning. With only some, it fails.

## Versions and changelog

- The tag is the version: `versionName`/`versionCode` come from `-PappVersion` (`versionCode` = major·10000 + minor·100 + patch), and the version and build number of the Mac and the iPhone app, by the same formula, from the argument of `apple/package.sh` and `apple/package-ios.sh`; never edit them. Release with `/personal-rules:release`.
- A change users would notice adds a fragment `changelog.d/<branch>.<type>.md` (see `changelog.d/README.md`); never edit `CHANGELOG.md` directly.
