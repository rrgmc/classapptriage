# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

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
