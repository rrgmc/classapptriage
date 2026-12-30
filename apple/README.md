# ClassApp Triage for the Mac

A native Mac app that sorts a ClassApp inbox into Important and Routine messages. The
[plan](../docs/plans/mac-app.md) lists the decisions and the milestones.

**In development. No version is released yet.** Today you can sign in, read and search messages, also
without a connection, open attachments, edit the rules, and get notifications for new Important messages.
Opening a message marks it as read only on the Mac: sending changes to ClassApp comes with milestone M2.

## Requirements

- macOS 26 or later.
- Xcode 26 or later. So far it was only built with Xcode 27.3.

There is nothing else to install. Xcode loads
[`classapp-lib`](https://github.com/rrgmc/classapp-lib), the API client and the rules.

## Build and test

Run these commands in this folder:

```sh
swift test --package-path TriageKit
xcodebuild test -project ClassAppTriage.xcodeproj -scheme ClassAppTriage -derivedDataPath DerivedData
xcodebuild build -project ClassAppTriage.xcodeproj -scheme ClassAppTriage -derivedDataPath DerivedData \
  -configuration Release
```

- The project signs ad hoc, so it needs no certificate. To sign with your own, put the settings into
  `Local.xcconfig` in this folder. Git ignores that file.
- `TRIAGEKIT_KEYCHAIN_TESTS=1 swift test --package-path TriageKit --filter KeychainTests` also tests the
  real Keychain, with an entry of its own that it deletes.
- To raise `classapp-lib`, change its version in `TriageKit/Package.swift` and in the project, then commit
  both `Package.resolved` files: in `TriageKit/`, and in
  `ClassAppTriage.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/`.

## Invented data

The scheme starts the debug build with `--invented`. The app then uses a server in memory, with invented
messages, polls and moments. It never connects to ClassApp, and never reads the Keychain or the data of
the real app. Tests always run this way. Release builds do not contain the server.

Without `--invented`, a debug build connects to ClassApp.

| Argument | Effect |
|---|---|
| `--signed-out` | Starts with the sign-in |
| `--offline` | No connection |
| `--slow` | Every answer takes 3 seconds |
| `--expired` | The session is expired |
| `--reject` | The server rejects every change |
| `--notifications=denied` | macOS does not allow notifications. With `undetermined`, the app asks first |
| `--keep` | Keeps the data of the last start with `--invented`, such as to test a restart |

Notifications and *Open at Login* only seem to work with `--invented`: the app asks for no permission, shows
nothing but the badge in the Dock, and registers nothing on the Mac.

The menu *Invented* switches the same faults while the app runs, and adds new messages. In the sign-in,
these values have a meaning:

| Value | Effect |
|---|---|
| A login that starts with `code` | Asks for a one-time code |
| A login that starts with `other` | Is another account |
| The password `wrong` or the code `wrong` | Is rejected |

Tests change the server directly: see `InventedServer.Behavior`, `InventedServer.update` and `TestApp`.

### Pictures

With `--picture`, the app takes a picture of its own window, writes it to the standard output as PNG and
quits. It stays behind the other windows and needs no permission:

```sh
"DerivedData/Build/Products/Debug/ClassApp Triage.app/Contents/MacOS/ClassApp Triage" \
  -AppleLanguages "(pt-BR)" --invented --picture --dark --size=1100x700 --message=1002 > picture.png
```

Write a value after `=`. The system takes a separate word for a file to open.

| Argument | Effect |
|---|---|
| `--size=1100x700`, `--dark` | The size and the look of the window |
| `--inbox=102`, `--mailbox=routine`, `--message=1002` | What is selected. Several messages: `--message=1001,1002` |
| `--sign-in=code@example.com`, `--password=wrong` | Tries to sign in. Use it with `--signed-out` |
| `--later-offline`, `--later-expired` | The fault starts after the first sync |
| `--renew` | Opens the sheet for an expired session |
| `--settings=0` | A picture of the settings, with the pane at this position |
| `--search=clara`, `--search-mailbox` | Searches the inbox, or only the mailbox |
| `--new-rule` | Opens the editor with a rule from the selected message |
| `--settings=1 --edit-rule` | Opens the last rule in the settings |
| `--quick-look` | A picture of Quick Look. The system draws the file itself, so the picture lacks it |
| `--wait=5` | Seconds to wait before the picture |

`InventedMessages.swift` lists the ids of the messages and what they contain.

## Layout

```text
apple/
  TriageKit/                 Swift package for macOS and iOS, without screens
    Sources/TriageKit/       session, storage, sync, queue of changes, rules file
    Sources/InventedClassApp/  the server with invented data, only in debug builds
    Tests/TriageKitTests/
  Mac/                       the Mac app, one folder per feature
  MacTests/
  Config/                    build settings and entitlements
  ClassAppTriage.xcodeproj   reads the folders by itself: adding a file does not change it
```

`TriageServices` starts and connects everything in `TriageKit`. `AppModel` holds it for the app, and
`MainWindowModel` holds what is selected and open.

### One folder per feature

A feature keeps its views, commands and texts in its folder in `Mac/`. The rest of the app already uses
the types below, so most work stays inside the folder. Types that show nothing today are marked with ∅.

| Milestone | Folder | Types that the app already uses |
|---|---|---|
| M2 | `Actions/` | `ActionsModel` with `sender` ∅, `ActionsUndoCommands` ∅, `ActionsMenuItems` ∅, `ActionsMailboxMenuItems` ∅, `ActionsContextMenuItems` ∅, `ActionsToolbarItems` ∅, `ActionsRowModifier` ∅, `ActionsListModifier` ∅ |
| M3 | `Rules/` | `RulesModel`, `RulesPane`, `RuleEditor`, `NewRuleSheet`, `RulesMessageMenuItems`, `RulesContextMenuItems` |
| M3 | `Search/` | `SearchModel`, `SearchModifier`, `NoSearchResults`, `SearchMenuItems` |
| M3 | `Notifications/` | `NotificationsModel`, `NotificationsPane`, `NotificationCenterAccess` |
| M3 | `Settings/` | `OpenAtLoginModel`, `OpenAtLoginSection`, `LoginItem` |
| M4 | `Moments/` | `MomentsFeature.isAvailable`, `MomentsList` ∅, `MomentReader` ∅ |
| M4 | `Polls/` | `PollsFeature.isAvailable`, `PollsSection` ∅ |
| M4 | `Sharing/` | `SharingMenuItems` ∅, `SharingContextMenuItems` ∅, `SharingToolbarItems` ∅ |
| M4 | `Printing/` | `PrintMenuItems` ∅ |

Setting `isAvailable` to true shows the moments in the sidebar and the menu, or replaces the notice for
polls in the reading pane.

These files list the features, with one line for each. Change them only to add a new place:

| File | Lists |
|---|---|
| `App/AppModel.swift` | The models that live as long as the app, and `start()` |
| `App/MenuBar.swift` | The menus and their order |
| `App/MainToolbar.swift` | The toolbar items |
| `App/MainWindow.swift` | The three columns |
| `Settings/SettingsWindow.swift` | The settings panes |
| `Messages/MessageList.swift` | The context menu and the modifiers of the list |

### Rules for the code

- **Commands** read the window with `@FocusedValue(\.mainWindow)`. Without a window it is nil, and the
  command is dimmed. `selectedMessages` are the messages to act on.
- **Texts** go into the string catalog of the folder, such as `Reader/Reader.xcstrings`, in English and
  Brazilian Portuguese. A key `openInWeb` there is `.Reader.openInWeb` in the code. Set the key to
  *Manually managed*, or it gets no such name. A folder without a catalog gets one with its first text.
- **Words of the server** in a text need `Text(plain:)`. `Text` alone reads Markdown in them.
- **Texts in the middle column** get no `fixedSize`. It makes the window's smallest size very tall, and the
  content then moves under the title bar.
- **Settings of a feature** are an extension of `AppSettings` in the feature's file, with `value` and `set`.
- **Tables of a feature** are a `SchemaPart` of their own, added to `Schema.parts`. Each part counts its
  versions by itself. Never change a migration that was merged.

### Rules, search and notifications

- **Every change of the rules** goes through `RulesEditor` in `TriageKit`. It saves the change and registers its
  undo. Undo brings back all rules as they were, so a change in one window ends the undo of another window.
- **A search** covers the whole inbox at first, because Apple's guidelines ask for the broader scope. It looks
  at the messages that are stored on the Mac. `MainWindowModel.messages` is what the list shows, so commands
  that use it or `selectedMessages` act on the messages that were found. A command for a whole mailbox must
  ask `MailLibrary` instead.
- **Which messages are notified** is decided by `MailStore.takeNewNotable`. It remembers in the database which
  messages it has seen, so each one is notified once.
- **The system's notifications and login items** are behind the protocols `NotificationCenterAccess` and
  `LoginItem`. `Invented/` has the versions for tests and invented data.

### The queue of changes

`TriageKit/Sources/TriageKit/Changes/` holds the seam for M2:

- `ChangeQueue` stores changes. `MailStore` implements it. `sendAfter` holds a change back, such as for
  the 30 seconds of a deletion.
- `merge` puts the waiting changes over the state of the server. The list, the counts and the reading pane
  already use the result.
- `ChangeSender` sends the waiting changes. Each sync calls it first. Give it to the app as
  `ActionsModel.sender`. Without one, changes wait.
- After sending, call `markSent`, not `remove`. The change then hides the old state of the server until a
  later sync has seen the new one.
