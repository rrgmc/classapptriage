# Triage for ClassApp (Android)

Native Android app (Kotlin, Jetpack Compose, Material 3, Android 8.0+ / minSdk 26)
that lists a ClassApp inbox, splits it into **Important** and **Routine**
messages with editable rules, and deletes or marks routine messages as read so
only the important ones remain.

The API client and the rule engine come from the Kotlin libraries of
[`rrgmc/classapp-lib`](https://github.com/rrgmc/classapp-lib), which Gradle downloads
from [JitPack](https://jitpack.io):

| Library | Spec |
| --- | --- |
| `classapp` | [`docs/API.md`](https://github.com/rrgmc/classapp-lib/blob/master/docs/API.md): the ClassApp API. |
| `classapp-triage` | [`docs/TRIAGE.md`](https://github.com/rrgmc/classapp-lib/blob/master/docs/TRIAGE.md): rule semantics and JSON format. |

Their version is `classapp` in `gradle/libs.versions.toml`.

## Features

- **Login** with email or phone + password. If the account requires a one-time
  code, it is sent automatically and the app asks for it. Only the access token
  (and refresh token) is stored, encrypted with an AES-GCM key held in the
  Android Keystore; the app never saves the password itself. Passwords can
  be kept in the system password manager (Credential Manager, e.g. Google
  Password Manager): the login screen offers saved ones, and after a password
  login the system asks whether to save it. The last email/phone is
  pre-filled. App data is excluded from
  backups. The app never asks for an API key or token: the login form is
  shown only when no token is stored (first run, after *Log out*, or after the
  server rejects the stored token with HTTP 401 — then it says the session
  expired, prefills the last email/phone and keeps the selected inbox).
- **Demo**: *Try the demo* on the sign-in screen opens the app with invented
  messages, and so does the login `demo` with the password `demo`. A server
  inside the app answers every request, and a request to any other address fails,
  so the demo never connects to ClassApp. It has its own settings and rules, which
  *Exit demo* deletes. A new message arrives after 30 seconds, to show a
  notification. The messages come from
  `apple/TriageKit/Sources/InventedClassApp/Resources/demo`, which the Mac app
  uses too.
- **Inbox picker** from the logged-in user's entities (remembered; switchable
  from the menu).
- **Message list** with Important / Routine tabs, showing sender, label, age (hours or days)
  and the rule that classified each message. Loads the most recent 200
  messages by default (configurable), with "load older messages" and
  pull-to-refresh.
- **Message view**: tap a message to open it full screen (subject, body with
  links, attachments, images inline). Opening it marks it read; the top bar
  can mark it unread again (it stays unread while the screen is open) or
  delete it.
- **Polls**: a message's polls show their options, deadline and your answer.
  Answering needs a connection and asks for confirmation, because ClassApp
  doesn't let an answer be changed. If the app can't confirm that an answer
  arrived, it blocks another one until the poll is reloaded.
- **Sharing**: the message view's *Share* button sends the message to another
  app as text, as images (pages of phone-screen size, since chat apps shrink a
  single tall picture until it can't be read), as a PDF, or as its attachments
  only. The first three carry the sender, date, title, body and reports; image
  attachments are drawn in the images and the PDF, other attachments are listed
  by name. The recipients are left out, since they can name a child or a class.
  Files are kept in the app's cache for a day and deleted on logout.
- **Moments**: the school's photo and video feed, opened from the messages
  screen's top bar. Photos show inline (swipe when a moment has several);
  videos and full-size photos open in an external app. Moments can be liked
  and unliked, and their photos and videos shared as files, without the
  caption: the one shown or all of them. Browsing the feed does not mark moments read, unlike the web
  app.
- **Actions**: on the Routine tab, *Mark all read* and *Delete all* (with
  confirmation). Long-press any message to multi-select, then mark read,
  mark unread, delete, or create a rule from its sender/label.
- **Rules editor**: add, edit, reorder and delete Important and Routine rules;
  label choices come from the organization's labels. Rules can be exported,
  imported, shared or copied as JSON in the portable format of
  [`docs/TRIAGE.md`](https://github.com/rrgmc/classapp-lib/blob/master/docs/TRIAGE.md). *Reset to defaults* restores the built-in rules.
- **Notifications** for new Important messages, checked about once an hour.
  They are on by default and can be turned off (or back on) with *Notify new
  important messages* in the messages screen's menu, or per channel in the
  system notification settings. On Android 13+ the app asks for the notification
  permission once; declining turns the feature off. The check is a WorkManager
  periodic job, so Android batches it with other background work and defers it
  in Doze. It runs only with a network connection and when the battery isn't
  low, and each run fetches a single page (50) of the inbox's unread folder
  (`UNREAD_BY_NTF`). Only messages the current rules classify as Important,
  and not sent by the inbox itself, are notified, each once. The first check
  after enabling (or after switching inbox) only records what is already
  unread. A notification disappears at the next check once its message has
  been read elsewhere; tapping it opens the message. Logging out cancels the
  check.

- **Updates**: once a day, when you open the app, it asks GitHub for the latest
  release. When that is newer, a notice shows what changed, once for each version,
  and *Download* opens the APK in the browser. The messages screen's menu also
  offers the download, and *Check for updates* there turns the check off. A build
  without a release version, such as a debug build, never checks, and neither does a
  copy that Google Play installed. To try it, build with `-PappVersion=0.1.0`.
- **About**: the messages screen's menu shows the version, and that the app is unofficial.
  The sign-in screen says so too. *About* also opens the [privacy policy](https://rrgmc.github.io/classapptriage/privacy.html)
  and the licenses of the libraries. Debug builds lack most of them: the plugin that collects them writes the
  list into release builds only.
- **Languages**: English and Brazilian Portuguese, following the device
  language (on Android 13+ it can also be chosen per app in system settings).
  The API `locale` follows the app language, so server messages match.
  Strings live in `res/values/strings.xml` and `res/values-pt-rBR/strings.xml`.

Classification follows [`docs/TRIAGE.md`](https://github.com/rrgmc/classapp-lib/blob/master/docs/TRIAGE.md): a message is Routine only if a routine
rule matches and no important rule does; anything unmatched stays Important.
Deleting sets the ClassApp `DELETED` status for your user (as the web app does).

## Build

Requires JDK 17+ and the Android SDK (platform 36). Point Gradle at the SDK
with `ANDROID_HOME` or a `local.properties` containing `sdk.dir=...`.

```sh
cd android
./gradlew testDebugUnitTest   # unit tests
./gradlew lintDebug
./gradlew assembleDebug       # -> app/build/outputs/apk/debug/ClassAppTriage-<version>-debug.apk
./gradlew installDebug        # install on a connected device/emulator
```

### Release builds

Pushing a `v*` tag builds the APK signed with the release key and attaches it
to the GitHub release as `classapptriage-v<version>.apk`, with a bundle for Google
Play, `classapptriage-v<version>.aab` (see [`play/`](play/README.md)). The release
fails when the two are not signed with the same key. The workflow reads
four repository secrets, and fails when they are missing:

| Secret | Value |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | The keystore file, base64-encoded. |
| `ANDROID_KEYSTORE_PASSWORD` | The keystore password. |
| `ANDROID_KEY_ALIAS` | The key's alias in the keystore. |
| `ANDROID_KEY_PASSWORD` | The key's password. |

To build one locally, set `SIGNING_STORE_FILE` (absolute path),
`SIGNING_STORE_PASSWORD`, `SIGNING_KEY_ALIAS` and `SIGNING_KEY_PASSWORD`, then
run `./gradlew assembleRelease -PappVersion=<version>`. The result is
`app/build/outputs/apk/release/ClassAppTriage-<version>-release.apk`. Without
these variables it is signed with the debug key.

Keep the keystore and its passwords safe: Android only installs an update
over an existing install when it is signed with the same key.

Debug builds use the application id suffix `.debug` and the committed
`debug.keystore`, so "Triage for ClassApp (debug)" installs alongside the release
app and debug APKs built anywhere update each other. Releases up to 0.7.0
published the debug APK, which the release app does not update: export the
rules, install the release app, sign in and import the rules, then uninstall
the debug app.

Or open `android/` in Android Studio.

## Layout

```
app/src/main/java/com/rrgmc/classapptriage/
  data/       TokenStore (encrypted session), RulesStore (rules.json), SettingsStore, API client of the session
  notify/     hourly Important-message check (WorkManager) and notifications
  share/      messages as text, images, PDF or attachments, and moments as files, for other apps
  ui/         Compose screens: login, entity picker, messages, rules
```
