# Plan: ClassApp Triage for the Mac

A native Mac app in Swift that does what the Android app does and works the way other Mac apps do.
The Android app (`android/`) is the reference for the features and their names. Apple's
[Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines/designing-for-macos)
decide how each of them works. When the two disagree, the guidelines win.

## Decisions

Decided with the owner on 2026-12-30:

- Each milestone is merged into `master` when it is finished and checked. Only M7 releases a version.
- The app needs macOS 26 or later.
- A deletion is held for 30 seconds before it is sent, so that Undo works. Deleting all routine
  messages also asks first. The reason: `classapp-lib` cannot restore a deleted message yet.
- Look, wording and default settings follow Apple's guidelines and the Android app's names. The owner
  reviews them later.

Technical choices:

- **SwiftUI**, with AppKit only where SwiftUI lacks something that a Mac app needs.
- **The API client and the rules** are the products `ClassApp` and `ClassAppTriage` of
  [`classapp-lib`](https://github.com/rrgmc/classapp-lib), from 0.2.1 up to the next minor version. They
  are never copied here. There are no other third-party packages.
- **`apple/`** holds everything, so that the planned iOS app can share code:

  ```text
  apple/
    TriageKit/                    Swift package for macOS and iOS, without screens
      Sources/TriageKit/          session, storage, sync, queue of changes, rules file
      Sources/InventedClassApp/   the server with invented data
      Tests/TriageKitTests/
    Mac/                          the Mac app, one folder per feature
      App/ Messages/ Reader/ Moments/ Rules/ Settings/ Notifications/ Account/ ...
    MacTests/
    Config/                       build settings and entitlements
    ClassAppTriage.xcodeproj      uses folders that Xcode reads by itself, so adding a file does not change it
  ```

- **Swift 6 language mode** with complete concurrency checking. Network and storage work stays off the
  main actor.
- **Storage** is SQLite, the system's library, in the app's container. It is excluded from backups and
  deleted on logout. The rules are kept on logout, as on Android, and so are the settings that are not
  about the account. A damaged database is replaced by an empty one, which loses the waiting changes. The
  next sync loads the messages again.
- **The session token** is only in the Keychain. The password is never saved or logged. Nothing that a
  message holds is written to a log.
- **App Sandbox and Hardened Runtime** are on, with only the entitlements that the features need. Xcode
  leaves the Hardened Runtime out of debug builds that are signed ad hoc.
- **The bundle ID** is `com.rrgmc.classapptriage`, and `com.rrgmc.classapptriage.debug` for debug builds,
  which have their own data and Keychain entries.
- **Signing:** the project signs ad hoc by default, so that anybody and CI can build it. A certificate or
  team goes into `apple/Local.xcconfig`, which git ignores.
- **Invented data:** a debug build started with `--invented` uses an in-memory server with invented
  messages, polls and moments, and never connects to ClassApp. Screens are tried and pictures are taken
  with it. Release builds do not contain it.
- **Texts** are in English and Brazilian Portuguese, in one string catalog per feature folder. Reuse the
  words of the Android app where the meaning is the same. The API `locale` follows the app's language.

## The window

One main window with three columns:

| Part | Content |
|---|---|
| Sidebar | For each inbox of the account: Important, Routine and Moments, with unread counts. It can be hidden |
| List | Sender with a picture, summary, label, age, read state, icons for the content, and the rule that matched |
| Reading pane | The message: subject, sender, date, recipients, body with links and pictures, attachments, reports and polls |

- **Toolbar:** standard items that the person can customize. Every item is also in the menu bar.
- **The window's title** is the mailbox, and its subtitle the inbox or the unread count.
- **State comes back** after a restart: window size and place, columns, and the selected mailbox. Logout
  forgets the mailbox and the login.
- **Closing the window does not quit.** The app keeps checking for messages. A click on the Dock icon opens
  the window again.

## Mac behavior

- Every command is in the menu bar, with the standard menus in their standard order. A command that cannot
  be used now is dimmed, not hidden. Standard shortcuts keep their meaning.
- ⇧-click, ⌘-click and the arrow keys select messages. Commands act on the whole selection. Right-click and
  swipe offer the same commands.
- Settings open with ⌘, and have the panes General, Rules, Notifications and Account.
- Everything works with VoiceOver and with only the keyboard. Light and dark mode, the accent color, reduced
  motion and increased contrast follow the system.
- Dialogs are rare. A failed sync shows in the window and never blocks it.

| Shortcut | Action |
|---|---|
| ⌘R | Sync now |
| ⌘F | Search |
| ⌘1, ⌘2, ⌘3 | Important, Routine, Moments |
| ⇧⌘U | Mark as read or unread |
| ⌫ | Delete |
| ⌘Z, ⇧⌘Z | Undo, redo |
| Space, ⌘Y | Quick Look of an attachment |
| ⌘P | Print the message |
| ⌃⌘S | Show or hide the sidebar |

## Offline

- **Works without a connection:** reading and searching what was loaded, editing rules, and marking
  messages as read, unread or deleted. A message counts as read when its content is shown.
- **Changes wait in a queue** that survives a restart. They are sent in order when the connection is back.
  Sending the same change twice does no harm.
- **What is kept:** the newest messages of each inbox, as many as the settings say, and the older ones that
  the person asked for.
- **Two places:** a waiting change wins over what the server says until it is sent. After that the server
  wins. A message that the server no longer lists disappears here too.
- **Sync** runs when the app starts, when the Mac wakes up or gets a connection, at an interval, and with ⌘R.
- **Needs a connection:** signing in, answering a poll, liking a moment, and files that were not opened
  before. The app says so in the place where the function is.
- **An expired session** keeps the saved data and the waiting changes, and asks the person to sign in again.
  Signing in with another account deletes them, after a warning when changes are waiting.
- **Message bodies are fetched ahead only for messages that the person has already read.** Nobody has checked
  yet whether fetching an unread message marks it as read on the server. Without a connection, an unread
  message that was never opened shows its summary and says why.

## Milestones

Each one is done when its tests pass, the app builds without warnings, both languages are complete, the
screens were looked at in light and dark mode with invented data, and the documents here say what is true.

- [x] **M1. Sign-in, window and offline reading.** The project, `TriageKit` with session, storage and sync,
  invented data, sign-in with password and one-time code, the account's inboxes, the three columns, the
  reading pane with pictures, attachments with Quick Look and drag, and reports. The menus, the settings
  window and the queue's interface, in a form that M2, M3 and M4 can extend in separate files.
- [x] **M2. Actions and undo.** Mark read and unread, delete, *Mark All Read* and *Delete All* for routine
  messages, selection, context menu and swipe, the queue of changes, the 30-second hold, undo and redo, and
  the state of the sync in the window.
- [x] **M3. Rules, search and notifications.** The rules pane with add, edit, delete, reorder by dragging,
  import, export and reset. A new rule from a message's sender or label. Search in the list. Notifications
  for new important messages, the Dock badge, and opening the app at login as an option.
- [x] **M4. Moments, polls, sharing and printing.** The moments feed with photos, videos, likes and sharing.
  Polls with a confirmed answer that is final. Sharing a message as text, picture, PDF or attachments, without
  its recipients. Printing.
- [x] **M5. Icon, CI and packaging.** The app icon from `docs/icon.svg`, CI on macOS that runs only when
  `apple/` changes, a script that builds, signs, notarizes and packages the app, and the release job.
- [x] **M6. Try it with a real account** (the owner). On December 30, 2026, these worked: signing in with a
  password, the lists and unread counts, reading, changes without a connection, undo, deleting one and
  several messages, notifications, attachments, sharing and printing. Still open, and no condition for M7:
  - The one-time code, as the server asked for none.
  - The answer to a poll.
  - Whether fetching an unread message marks it as read. Opening one also marks it, so the trial cannot tell.
- [ ] **M7. First release** (the owner). It needs, in this order:
  1. M6 done.
  2. The five secrets for the Mac app in GitHub. [`apple/README.md`](../../apple/README.md#secrets-for-a-release)
     says how to get them. Until then, a release has only the Android app.
  3. The documents that say that the Mac app is not released: `README.md`, `apple/README.md` and the
     fragment in `changelog.d/`.
  4. A test release `vX.Y.Z-rc.1`, which GitHub marks as a prerelease. It is the first run that signs and
     notarizes. Download its disk image with a browser, and check that the app opens without a warning.
  5. The release.

M1 comes first. M2, M3 and M4 can then run side by side. M5 needs M1.
