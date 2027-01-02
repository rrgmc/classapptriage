# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.1.1] - 2027-01-02

### Fixed

- Mac: the list no longer stays empty sometimes after the app opens, until you choose another mailbox.
- iPhone: the inbox is chosen before the lists appear, so that they cannot stay empty after the app opens.

## [1.1.0] - 2027-01-02

### Added

- iPhone and iPad: each release now has the app in development as an `.ipa` file, for iOS and iPadOS 17 or later. It has no signature, so you have to sign it with your own Apple Account before you can install it. The [README](https://github.com/rrgmc/classapptriage/blob/master/apple/README.md#install-it-from-a-release) says how.

### Changed

- The Android and Mac apps work as in 1.0.0.

## [1.0.0] - 2027-01-01

### Changed

- This is the first stable version. The apps work as in 0.11.0.
- The privacy policy now has a contact address.

## [0.11.0] - 2027-01-01

### Added

- *Try the demo* on the sign-in screen opens the app with invented messages, without an account and without a connection to ClassApp. *Exit demo* returns to the sign-in.
- Both apps link a privacy policy and show the licenses of their libraries: under *About* on Android, and in the *Help* menu on the Mac.
- Both apps say that they are unofficial and not affiliated with ClassApp: in the sign-in and under *About*. On Android, *About* is new in the menu of the messages.

### Changed

- The apps have a new name: *Triage for ClassApp*, and *Triagem para ClassApp* in Portuguese. Your settings, rules and session stay as they are.
- Mac: the app's file is now named *Triage for ClassApp*, so the update does not replace the old *ClassApp Triage* in the *Applications* folder. Quit the old app, move it to the Trash, and then open the new one. Both use the same messages, settings and session, so nothing is lost, but do not run them at the same time. If you use *Open at Login*, turn it off and on again in the new app.
- The icon is new: an envelope with a funnel.
- Android: the app is made for Android 16.

### Fixed

- Android: logging out now also deletes the pictures that the app had shown.
- Android: the number of unread messages no longer covers the total in the tabs *Important* and *Routine*.

## [0.10.1] - 2026-12-30

### Changed

- The apps work as in 0.10.0. The file `update.json` of a release, which tells them about a newer version, now also names the Android package.

## [0.10.0] - 2026-12-30

### Added

- Both apps tell you when a newer version is out, with what changed and a link to download it. They ask GitHub once a day, and you can turn that off: on Android in the menu of the messages, on the Mac in the settings under *General*.

## [0.9.0] - 2026-12-30

### Added

- Mac: a native app for macOS 26 or later, on Apple silicon and Intel. It sorts the inbox into Important and Routine with the same rules files as the Android app, and shows messages, moments and polls.
- Mac: messages that were loaded can be read and searched without a connection. Changes made meanwhile are sent when the connection is back.
- Mac: messages can be marked as read or unread and deleted, also several at once. Undo takes that back, for a deletion within 30 seconds.
- Mac: new Important messages are notified, and the Dock icon shows how many are unread.
- Mac: messages can be shared as text, picture, PDF or attachments, and printed.

## [0.8.2] - 2026-12-30

### Fixed

- Android: when the app scans more than 500 messages, unread messages beyond the 500 newest unread ones are no longer shown as read.

## [0.8.1] - 2026-12-30

### Fixed

- Android: pictures placed inside the text of a message are shown, and are included when it is shared as image or PDF.

## [0.8.0] - 2026-12-30

### Changed

- Android: releases now carry the release app, signed with a private key, instead of the debug app. It installs as a separate app: export your rules from the debug app, install the new one, sign in and import the rules, then uninstall the debug app.

## [0.7.0] - 2026-12-30

### Added

- Polls attached to a message are shown in the app and can be answered, with a confirmation first.
- Android: messages can be shared with other apps as text, images or a PDF, or as their attachments only.
- Android: photos and videos of a moment can be shared with other apps, one or all of them.
