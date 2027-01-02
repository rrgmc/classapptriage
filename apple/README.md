# Triage for ClassApp, for the Mac and the iPhone

Native apps that sort a ClassApp inbox into Important and Routine messages. They share most of their code.

- **The Mac app** is released. Its [plan](../docs/plans/mac-app.md) lists the decisions and the milestones.
- **The iPhone app** is in development. Releases after 1.0.0 have it as a file without a signature, which you
  [sign yourself](#install-it-from-a-release). Its [plan](../docs/plans/ios-app.md) says what is done. See
  [The iPhone app](#the-iphone-app).

Up to "The iPhone app", this page describes the Mac app, unless it says otherwise.

**To install the Mac app,** download the `.dmg` file of the
[latest release](https://github.com/rrgmc/classapptriage/releases/latest), open it, and drag the app onto
*Applications*. It runs on Apple silicon and Intel Macs with macOS 26 or later.

You can read and search messages, also without a connection, open attachments, mark messages as read or
unread, and delete them. A deletion waits 30 seconds before it is sent, so that Undo works. You can also
edit the rules, get notifications for new Important messages, see and like moments, answer polls, and share,
export and print messages.

Once a day, the app asks GitHub for the latest release. When that is newer, it shows what changed, once for each
version, and *Download* opens the disk image in the browser. The switch is in the settings, under *General*. A
build without a release version, such as a debug build, never checks.

## Requirements to build it

- macOS 26 or later.
- Xcode 26 or later. CI builds it with Xcode 26.6.
- For the iPhone app, a simulator with iOS 26 or later. Xcode downloads one in *Settings*, *Components*.

There is nothing else to install. Xcode loads
[`classapp-lib`](https://github.com/rrgmc/classapp-lib), the API client and the rules, and
[`personal-ai-shared`](https://github.com/RangelReale/personal-ai-shared), which reads what a release says
about itself.

## Build and test

Run these commands in this folder:

```sh
swift test --package-path TriageKit
xcodebuild test -project ClassAppTriage.xcodeproj -scheme ClassAppTriage -derivedDataPath DerivedData
xcodebuild build -project ClassAppTriage.xcodeproj -scheme ClassAppTriage -derivedDataPath DerivedData \
  -configuration Release
xcodebuild test -project ClassAppTriage.xcodeproj -scheme ClassAppTriageiOS -derivedDataPath DerivedData \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

- The last command tests the iPhone app, and also runs the tests of `TriageKit` in the simulator. Use the name of a
  simulator that you have. Run it with an iPad too, which also tests the sidebar.
  `-only-testing:ClassAppTriageiOSTests` or `-only-testing:TriageKitTests` runs one of them.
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
the real app. Tests always run this way. Release builds contain the server for the demo, but not the
arguments, the menu and the faults below.

Without `--invented`, a debug build connects to ClassApp.

| Argument | Effect |
|---|---|
| `--signed-out` | Starts with the sign-in |
| `--offline` | No connection |
| `--slow` | Every answer takes 3 seconds |
| `--expired` | The session is expired |
| `--reject` | The server rejects every change |
| `--notifications=denied` | macOS does not allow notifications. With `undetermined`, the app asks first |
| `--update=1.2.0` | A newer version of the app is out. Without it, the app never looks for one |
| `--keep` | Keeps the data of the last start with `--invented`, such as to test a restart |
| `--data=name` | Keeps the data in a place with this name. Debug builds that run at the same time need it |
| `--quiet` | Keeps every window out of sight |
| `--show-windows` | Shows the windows of `--picture` |

Notifications and *Open at Login* only seem to work with `--invented`: the app asks for no permission, shows
nothing but the badge in the Dock, and registers nothing on the Mac.

The menu *Invented* switches the same faults while the app runs, and adds new messages. In the sign-in,
these values have a meaning:

| Value | Effect |
|---|---|
| A login that starts with `code` | Asks for a one-time code |
| A login that starts with `other` | Is another account |
| The password `wrong` or the code `wrong` | Is rejected |

Tests and `--picture` always keep their windows out of sight, so that they do not disturb the person who
works on the Mac: see `QuietWindows`. Add `--quiet` to any other start that nobody has to look at.

Tests change the server directly: see `InventedServer.Behavior`, `InventedServer.update` and `TestApp`.

### Pictures

With `--picture`, the app takes a picture of its own window, writes it to the standard output as PNG and
quits. The window stays out of sight, and the picture needs no permission:

```sh
"DerivedData/Build/Products/Debug/Triage for ClassApp.app/Contents/MacOS/Triage for ClassApp" \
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
| `--mark-unread`, `--delete` | Changes the selected messages |
| `--then=offline` | A fault that starts after these changes: `offline`, `expired`, `reject` or `faulty` |
| `--delete-all` | Opens the question before all routine messages are deleted |
| `--mailbox=moments`, `--moment=3001` | Opens a moment |
| `--like`, `--play` | Likes the open moment, or plays its video |
| `--answer=6011` | Answers the poll of the open message with this option, without the question |
| `--lost=createSurveyResult` | The server does these GraphQL operations, but its answers are lost |
| `--unreachable=createSurveyResult` | These GraphQL operations never arrive. Several names: separate them with commas |
| `--print` | Opens the print dialog for the open message |
| `--click=475,273/524,326` | Clicks these points of the window, counted from its top left |
| `--export=pdf` | Writes what sharing makes of the open message, instead of a picture of the window: `pdf`, `text` or `picture`, with `--page=2` for a later page |
| `--too-late` | Shows the notice for an Undo that came too late |
| `--settings=0` | A picture of the settings, with the pane at this position |
| `--search=clara`, `--search-mailbox` | Searches the inbox, or only the mailbox |
| `--demo` | Opens the demo. Use it with `--signed-out` |
| `--new-rule` | Opens the editor with a rule from the selected message |
| `--settings=1 --edit-rule` | Opens the last rule in the settings |
| `--about`, `--licenses` | A picture of the About window, or of the licenses |
| `--active` | Draws the window as if it had the focus |
| `--demo-rules` | Starts with the rules of the demo, which also know the English messages |
| `--quick-look` | A picture of Quick Look. The system draws the file itself, so the picture lacks it |
| `--wait=5` | Seconds to wait before the picture |

`TriageKit/Sources/InventedClassApp/Resources/demo/content.json` has the messages, with their ids, and the
files are next to it. The Android app reads the same folder.

## Demo

*Try the demo* on the sign-in opens the app with the same invented messages, in every build. The login
`demo` with the password `demo` does the same. `AppHost` chooses whether the windows show the real app or
the demo, and `DemoSession` is the demo. It has its own folder, settings and rules, which *Exit Demo*
deletes. It opens no connection, never reads the Keychain, and looks for no updates. Links in messages
still open the browser.

## Icon

`Shared/AppIcon.icon` is an Icon Composer document with the drawing in layers, for the Mac and the iPhone. The system
adds the shape, the margins and the shadows, and makes the dark, clear and tinted looks. `python3 make-icon.py` makes the
document again from `docs/icon.svg`. Change the script and not the document.

To look at it, open it in Icon Composer (in Xcode, *Open Developer Tool*), or write a picture:

```sh
"$(xcode-select -p)/../Applications/Icon Composer.app/Contents/Executables/ictool" Shared/AppIcon.icon \
  --export-image --output-file icon.png --platform macOS --rendition Dark --width 256 --height 256 --scale 1
```

The other renditions are `Default`, `TintedLight`, `TintedDark`, `ClearLight` and `ClearDark`. For the iPhone, write
`--platform iOS`.

A debug build has the same icon and the name *Triage for ClassApp (debug)*, from `Mac/Invented/InfoPlist.xcstrings`.
A text for the `Info.plist` goes into that file and into `Mac/App/InfoPlist.xcstrings`.

## Packaging

```sh
bash package.sh 1.2.0
```

This builds the release app for Apple silicon and Intel, and makes `dist/ClassAppTriage-1.2.0-mac.dmg`. It
then checks the app in the disk image: version, architectures, signature, hardened runtime, and that the
entitlements are those of `Config/Mac.entitlements`. The build number comes from the version: 1.2.0 is 10200.

- **Without a certificate** the app is signed ad hoc. That is good for a test on this Mac. macOS blocks the
  app on other Macs.
- **With a certificate:** `bash package.sh 1.2.0 "Developer ID Application"`.
- **To notarize too**, set `NOTARY_KEY` (the path of the `.p8` file), `NOTARY_KEY_ID` and `NOTARY_ISSUER`.
  Apple then checks the disk image, and its ticket is attached to it, so that the app also opens on a Mac
  without a connection.

There is only a disk image and no ZIP file. It shows people where the app goes, and it can carry Apple's
ticket, which a ZIP file cannot.

A `v*` tag does all of this in GitHub and attaches the disk image to the release.

### Secrets for a release

GitHub needs five secrets to sign and notarize the Mac app. With none of them, a release has only the
Android app. With only some of them, the release fails. You need a paid membership of the Apple Developer
Program.

| Secret | What it holds |
|---|---|
| `MACOS_CERTIFICATE_P12` | The *Developer ID Application* certificate with its private key: a `.p12` file as base64 |
| `MACOS_CERTIFICATE_PASSWORD` | The password of the `.p12` file |
| `NOTARY_API_KEY` | A key for the App Store Connect API: the text of its `.p8` file, or the file as base64 |
| `NOTARY_API_KEY_ID` | The ID of that key |
| `NOTARY_API_ISSUER` | The issuer ID of the keys |

A certificate and a key that you already use for another app work here too.

1. **Get the certificate.** In Xcode, open *Settings*, *Apple Accounts*, your team, *Manage Certificates*.
   Add a *Developer ID Application* certificate if there is none. Only the account holder can do that.
2. **Export it.** Control-click the certificate there and export it as `certificate.p12`, with a new
   password.
3. **Get the key.** In [App Store Connect](https://appstoreconnect.apple.com), open *Users and Access*,
   *Integrations*, *App Store Connect API*, *Team Keys*. Add a key with the role *Developer*. Download its
   `.p8` file: Apple offers it only once. The page also shows the key ID and, above the list, the issuer ID.
4. **Add the secrets**, in the folder of this repository:

   ```sh
   base64 -i certificate.p12 | gh secret set MACOS_CERTIFICATE_P12
   gh secret set MACOS_CERTIFICATE_PASSWORD   # asks for the value, as the last two do
   gh secret set NOTARY_API_KEY < AuthKey_XXXXXXXXXX.p8
   gh secret set NOTARY_API_KEY_ID
   gh secret set NOTARY_API_ISSUER
   ```

5. **Clean up.** Keep the `.p12` and `.p8` files and the password in a password manager, and delete the
   copies on the disk. Never put them into this folder: the repository is public.

A certificate expires after some years. Repeat the steps 1, 2 and 4 then. Apps that were already released
keep working.

## The iPhone app

It runs on iPhones and iPads with iOS or iPadOS 17 or later. Where this page says iPhone, it also means the iPad. So far it has the sign-in, the tabs, the lists, the messages with their files,
reports and polls, the commands for messages with *Undo*, the search, the moments, the rules, sharing and printing,
background checks with notifications, About with the licenses, and the demo. The scheme `ClassAppTriageiOS` starts debug
builds with `--invented`, as on the Mac.

A debug build connects to ClassApp without `--invented`, also when you open it from the Home Screen.

A debug build is called *Triage debug* under the icon, from `iOS/Invented/InfoPlist.xcstrings`. A text for the
`Info.plist` goes into that file and into `iOS/App/InfoPlist.xcstrings`.

`iOS/App/PrivacyInfo.xcprivacy` tells Apple why the app uses `UserDefaults`. An API from Apple's
[list](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api), such as the
dates of files or the free space, needs an entry there too.

### Tabs and columns

`MainScreen` arranges the messages by the size of the window, never by the model of the device. `Arrangement` has the
numbers, and the rules for them in `ArrangementTests`:

| Window | Layout |
|---|---|
| Narrow, such as an iPhone, or an app next to another one on an iPad | `MainTabs`: one thing after the other |
| Wide and low, such as a large iPhone that lies on its side | `MainTabs`: the list and the message side by side |
| Wide and high, such as an iPad | `MainColumns`: the inboxes in a sidebar, the list and the message, as on the Mac. In portrait, a button shows the sidebar |

Both layouts show the state of `MainScreenModel`, so what is open stays open when the window changes. The app has one
window, because all screens share that state. The system remembers which columns were hidden.

### iOS 17

- **`App/OlderSystems.swift`** has what differs before iOS 26: the buttons of sheets, and the background of the floating
  bars. `MainTabs` and `InboxTitle` have a second form too. `observedValues` in `TriageKit` stands in for `Observations`.
- **An SF Symbol that iOS 17 lacks shows nothing,** and the compiler does not say so. Apple renamed several in iOS 18:
  write `doc.text` and not `text.document`.
- **The split view of iOS 17 does not always go back to the list** when the app closes a message, such as after a
  deletion. `TwoColumns` uses a stack instead in narrow windows before iOS 26. Use it for every list with something open.
- **Xcode's newest simulator hides the differences.** Try a change on a device with iOS 17, or download its simulator.

### Install it on your iPhone

For real use, install a release build. It has the name *Triage* and ignores `--invented`. A debug build is another app,
with its own data, and the scheme starts it with invented messages.

1. Create `Local.xcconfig` in this folder with your team, as in `DEVELOPMENT_TEAM = ABCDE12345`. Your team's ID is on
   [Apple's membership page](https://developer.apple.com/account#MembershipDetailsCard). Git ignores the file.
2. In Xcode, open *Settings*, *Apple Accounts*, and add your Apple Account if it is missing.
3. Connect the iPhone with a cable, unlock it and trust the Mac. On the iPhone, switch on *Settings*, *Privacy &
   Security*, *Developer Mode*. It restarts.
4. Open `ClassAppTriage.xcodeproj`. Choose *Product*, *Scheme*, *Manage Schemes*. Duplicate `ClassAppTriageiOS`, give the
   copy a name, and switch off *Shared* for it. The copy is then only on your Mac, and the scheme in git does not change.
5. Edit the copy: under *Run*, *Info*, set *Build Configuration* to *Release*.
6. Choose the copy and your iPhone in the toolbar, and press *Run*. Xcode makes the certificate and the profile, and
   registers the iPhone and the bundle ID with your team.
7. If the iPhone does not trust the developer, allow it in *Settings*, *General*, *VPN & Device Management*.

Then open the app from the Home Screen. Press *Run* again to install a newer build: the data stays. With a free account
the app opens for 7 days, and then needs another *Run*.

### Install it from a release

Releases after 1.0.0 have the file `ClassAppTriage-<version>-ios.ipa`. It has no signature, and iOS refuses it like that.
Sign it with a development certificate and a profile of your own that covers your device, with a tool of your choice,
and install it with Xcode's *Devices and Simulators* window or `xcrun devicectl device install app`. The limits of a free
account are the same as above. The app does not tell you about newer versions.

`bash package-ios.sh 1.2.0` makes the file as `dist/ClassAppTriage-1.2.0-ios.ipa`, and checks the version, the oldest
iOS, and that the file has no signature and no profile. The build number is that of the [Mac app](#packaging). A `v*` tag
runs the script in GitHub after the tests, and needs no secrets for it. Apple does not check the file.

### Pictures of the iPhone app

The app opens a screen by itself, and the simulator takes the picture:

```sh
xcrun simctl install booted "DerivedData/Build/Products/Debug-iphonesimulator/Triage for ClassApp.app"
xcrun simctl ui booted appearance dark
xcrun simctl ui booted content_size accessibility-extra-extra-extra-large
xcrun simctl launch --terminate-running-process booted com.rrgmc.classapptriage.debug \
  --invented --tab=routine -AppleLanguages "(pt-BR)" -AppleLocale pt_BR
xcrun simctl io booted screenshot picture.png
```

With `--console-pty`, `launch` shows what the app prints. `--ready` means that the screen is open. With several
simulators, write the UDID of yours instead of `booted`. These arguments work as on the Mac: `--signed-out`,
`--offline`, `--slow`, `--expired`, `--reject`, `--keep`, `--data=name`, `--demo-rules`, `--demo`, `--inbox=102`,
`--message=1002`, `--sign-in=code@example.com`, `--password=wrong`, `--later-offline`, `--later-expired`, `--renew`,
`--mark-unread`, `--delete`, `--then=reject`, `--delete-all`, `--too-late`, `--search=clara`, `--moment=3001`, `--like`,
`--play`, `--answer=6011`, `--lost`, `--unreachable`, `--new-rule` and `--print`. The iPhone app also has these:

| Argument | Effect |
|---|---|
| `--tab=routine` | Opens a tab: `important`, `routine`, `moments` or `search` |
| `--select=1001,1002` | Selects these messages of the tab. `--mark-unread` and `--delete` change them, or the open message |
| `--scroll=0.5` | Scrolls the open message, or the settings: 0 is the top, and 1 the end |
| `--share=pdf` | Opens the share sheet for the open message: `text`, `picture`, `pdf` or `attachments` |
| `--settings` | Opens the settings, where *Invented* switches the faults and adds messages |
| `--notifications=undetermined` | iOS was not asked yet, so the app offers notifications. With `denied`, iOS does not allow them |
| `--refresh=off` | Background App Refresh is off. With `restricted`, this iPhone does not allow it |
| `--check` | Adds a new message, leaves the app, runs a background check and comes back. Prints how it went, without texts |
| `--notification=2001` | Does what a tap on the notification of this message does. `9999` is a message that is gone |
| `--landscape` | Turns the screen |
| `--tap-on="Settings/Log Out…"` | Taps what has these labels, one after the other. `--message=1002 --tap-on=Parque.jpg` opens a photo, and `--settings --tap-on=Rules` the rules. It scrolls a list to find a row. `--settings --tap-on=About/Licenses` opens the licenses |

To see stored messages without a connection, start the app once, wait until it has loaded them, and start it again with
`--keep --offline`. `--later-offline --message=1001` shows a message that is not stored. A large iPhone, such as an
iPhone 18 Pro Max, has a wide window with `--landscape`. Turn an iPad in the simulator itself: it ignores the argument.

`--tap-on` finds what VoiceOver finds. SwiftUI only offers that after accessibility is switched on in the simulator, once:

```sh
xcrun simctl spawn booted defaults write com.apple.Accessibility ApplicationAccessibilityEnabled -bool true
```

### Background checks

iOS decides when the app may look for new messages without a person. The task is called `<bundle ID>.check-messages`, and
`Config/iOS-Info.plist` names it. `BackgroundChecks` runs the check, and `CheckScheduler` is all that it knows of iOS.

**With invented data,** nothing is asked of iOS, because iOS would start the app again without `--invented`. Use
`--check`, or *Check as in the Background* in the settings, under *Invented*.

**On a real iPhone,** start a check from the debugger. A simulator has no background checks.

1. In the scheme `ClassAppTriageiOS`, under *Run*, *Arguments*, uncheck `--invented`. The app then connects to ClassApp
   with your account. Do not commit this change.
2. Start the app from Xcode, sign in, and allow notifications.
3. Go to the Home Screen. The app then asks iOS for the next check.
4. In Xcode, pause the app. To try a locked iPhone, lock it now.
5. Write this after `(lldb)`, and let the app continue:

   ```text
   e -l objc -- (void)[[BGTaskScheduler sharedScheduler] _simulateLaunchForTaskWithIdentifier:@"com.rrgmc.classapptriage.debug.check-messages"]
   ```

6. To end the check early, as iOS does when its time is over, pause the app again during the check and write:

   ```text
   e -l objc -- (void)[[BGTaskScheduler sharedScheduler] _simulateExpirationForTaskWithIdentifier:@"com.rrgmc.classapptriage.debug.check-messages"]
   ```

These commands are for a debug build. For a [release build](#install-it-on-your-iphone), leave out `.debug`.

Apple [describes both commands](https://developer.apple.com/documentation/backgroundtasks/starting-and-terminating-tasks-during-development).
They are private functions of iOS. Never call them in the code: the App Store refuses that.

## Layout

```text
apple/
  TriageKit/                 Swift package for macOS and iOS, without screens
    Sources/TriageKit/       session, storage, sync, queue of changes, rules file
    Sources/InventedClassApp/  the server with invented data, for the demo and the tests
    Tests/TriageKitTests/
  Shared/                    views, models and texts that both apps need, one folder per feature
  Mac/                       the Mac app, one folder per feature
  MacTests/
  iOS/                       the iPhone app, one folder per feature
  iOSTests/
  Config/                    build settings and entitlements
  ClassAppTriage.xcodeproj   reads the folders by itself: adding a file does not change it
```

`TriageServices` starts and connects everything in `TriageKit`. Each app has an `AppModel` that holds it. What is
selected and open is in `MainWindowModel` on the Mac, and in `MainScreenModel` and `ReadingModel` on the iPhone.

### Code for both apps

- **Move a file to `Shared/` when the iPhone needs it**, in a commit that changes nothing in the Mac app. What only one
  app uses stays in the folder of that app, such as `Mac/Invented/InventedMode+Mac.swift`.
- **`AppModel` and `NoticeRow`** are in both apps, under the same name. Code in `Shared/` uses them, so their members
  that it needs must stay the same in both. `BodyText` and `FilePreview` also have the same name in both.
- **A string catalog moves as a whole.** An app cannot have two catalogs with the same name, so later texts of that
  feature also go into the one in `Shared/`.
- **A text that names the device** varies by device in the catalog, with one entry each for the Mac, the iPhone and the
  iPad. A plural does not fit into the entry for *Other*.
- **No API newer than macOS 26 and [iOS 17](#ios-17)** without an availability check. CI tests with iOS 26.

### One folder per feature: the iPhone

These are the places of the milestones of the [plan](../docs/plans/ios-app.md#milestones):

| Milestone | Folders in `iOS/` | Where it connects |
|---|---|---|
| I3, done | `Actions/`, `Search/` | The swipes and the menu of a row in `Messages/MessageList.swift`. Buttons for the open message in `Reader/MessageToolbar.swift` |
| I5, done | `Rules/`, `Moments/`, `Sharing/`, `Printing/`, and `Polls/` in `Shared/` | The tab in `App/MainTabs.swift`, the section in `Settings/SettingsSheet.swift`, and the share button and the menu in `Reader/MessageToolbar.swift` |
| I4, done | `Notifications/`, `Sync/`, and `Notifications/` in `Shared/` | `start()`, `stop()`, `personCame()` and `personLeft()` in `App/AppModel.swift`, `App/AppDelegate.swift`, the sections in `Settings/SettingsSheet.swift`, and the offer in `Messages/MessageList.swift` |
| I6, prepared | `About/`, also in `Shared/` | The section in `Settings/SettingsSheet.swift` |

These files list the features, with one line for each:

| File | Lists |
|---|---|
| `App/AppModel.swift` | The models that live as long as the app, and `start()` |
| `App/MainTabs.swift` | The tabs |
| `App/MainColumns.swift` | The same parts for a large window: the sidebar, the list and the open message |
| `App/MainScreen.swift` | The sheets over both |
| `Settings/SettingsSheet.swift` | The sections of the settings |
| `Messages/MessageList.swift` | What every list of messages shows, and, in `menu(for:)`, the menu that a touch and hold opens |
| `App/FloatingBar.swift` | The bars above the tab bar |
| `Reader/MessageScreen.swift` | The parts of a message, in `MessageContent` |
| `Reader/MessageToolbar.swift` | The buttons and the menu for the open message |
| `Invented/InventedStart.swift` | The arguments that open a screen |

**Rules, moments and sharing on the iPhone.** They are done, and use the models and texts in `Shared/`:

- **Rules:** `RulesScreen` in the settings has the list. `NewRuleButton` is the item that makes a rule from a message:
  it sets `MainScreenModel.ruleDraft`, and the editor opens over the tabs. After a deletion, an import or a reset, a bar
  offers *Undo*, because an iPhone has no Edit menu.
- **Rules files:** `Tests/TriageKitTests/Files/rules-apple.json` is what the Mac and the iPhone write. A test on both
  compares it byte for byte. The same tests read the files in `android/app/src/test/resources`.
- **Moments:** `MomentsTab` shows the feed and the open moment side by side in a wide window, as `ReadingSplit` does for
  messages, with the same `BottomBars`.
- **Sharing:** `SharingModel` prepares what is shared, and `SharingSheets` shows the share sheet, the question about
  missing images and the problems. Nothing else opens the share sheet.
- **The system calls the share sheet's items and the print renderer on other threads.** `SharedItem`,
  `MessagePageRenderer`, `MessagePages` and `BodyStyle` are therefore `nonisolated`.

**Messages on the iPhone.** Every tab that lists messages uses `ReadingSplit`, with `MessageRows` in it, and has its own
`ReadingModel` in `MainScreenModel.readings`. To open a message from anywhere, set `ReadingModel.key` or call
`MainScreenModel.open`. An opened message counts as read, so nothing may set the key without a tap. Only the tab in
front tries again to load a message that was missing.

**Commands on the iPhone.** They go through `ActionsModel`, as on the Mac. `MainScreenModel.messages` is what the list in
front shows, and `selectedMessages` are the selected ones of it. A command for a whole mailbox uses `wholeMailbox`.
`ReadingModel.selected` holds the selection of several messages, and is nil while a tap opens a message. `UndoBar` offers
to take the last deletion back until the server has it.

**When the person leaves the app,** `SendAfterLeaving` asks iOS for more time and waits in
`ChangeDelivery.sendWaitingChanges`. What is not sent by then goes out with the next background check or start, before the
messages are loaded.

**Without a person,** iOS starts the app for a check, also without a window and on a locked iPhone:

- **Nothing that a check needs may depend on a view.** `AppDelegate` registers the task and starts the app.
  `AppModel.start()` syncs only when a person sees the app.
- **A check loads the lists and never a content**, because the server counts a loaded message as read.
  `SyncController.loadsContents` is false while nobody sees the app. `MainScreenModel` then opens nothing either.
- **When its time is over, a check ends at once.** `SyncController.cancel()` does not wait for the server. What was stored
  by then is notified.
- **Files and the Keychain entry must stay readable on a locked iPhone.** Never give them a stricter protection than
  *until the first unlock*. Tests look at both.
- **Before the first unlock after a restart** nothing can be read, and the app would look signed out. `FirstUnlock` waits.
- **No check is asked for** when nobody is signed in, when the session expired, when the person turned the checks off, or in
  the demo.

**Notifications on the iPhone.** `NotificationsModel` is that of the Mac. The app never asks iOS by itself, because iOS asks
only once: `NotificationsOffer` above the Important messages says what is notified, and a tap on *Notify Me* asks.
`AppModel.show` opens a message from its notification and closes whatever covers it. What is open stays open behind
something that fills the screen, and closes at a logout: see `MainScreenModel.followAccount`.

### One folder per feature: the Mac

A feature keeps its views, commands and texts in its folder in `Mac/`. The rest of the app already uses
the types below, so most work stays inside the folder.

| Milestone | Folder | Types that the app already uses |
|---|---|---|
| M2, done | `Actions/` | `ActionsModel` (in `Shared/`), `ActionsNotice`, and the menu, toolbar and swipe items in `ActionsCommands.swift` |
| M3, done | `Rules/` | `RulesModel`, `RulesPane`, `RuleEditor`, `NewRuleSheet`, `RulesMessageMenuItems`, `RulesContextMenuItems` |
| M3, done | `Search/` | `SearchModel` and `NoSearchResults` (in `Shared/`), `SearchModifier`, `SearchMenuItems` |
| M3, done | `Notifications/` | `NotificationsModel` and `NotificationCenterAccess` (in `Shared/`), `NotificationsPane` |
| M3, done | `Settings/` | `OpenAtLoginModel`, `OpenAtLoginSection`, `LoginItem` |
| M4, done | `Moments/` | `MomentsModel`, `MomentsList`, `MomentReader`, `MomentsMenuItems` |
| M4, done | `Polls/` in `Shared/` | `PollsSection` |
| M4, done | `Sharing/` | `SharingModel`, and the menu, context menu and toolbar items in `SharingFeature.swift` |
| M4, done | `Printing/` | `PrintMenuItems`, and `MessagePages`, which sharing also uses |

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

- **Commands** of the Mac app read the window with `@FocusedValue(\.mainWindow)`. Without a window it is nil, and the
  command is dimmed. `selectedMessages` are the messages to act on.
- **Texts** go into the string catalog of the folder, such as `Reader/Reader.xcstrings`, in English and
  Brazilian Portuguese. A key `openInWeb` there is `.Reader.openInWeb` in the code. Set the key to
  *Manually managed*, or it gets no such name. A folder without a catalog gets one with its first text.
- **Words of the server** in a text need `Text(plain:)`. `Text` alone reads Markdown in them.
- **Texts in the middle column** of the Mac app get no `fixedSize`. It makes the window's smallest size very tall, and the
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
  use `wholeMailbox` instead.
- **Which messages are notified** is decided by `MailStore.takeNewNotable`. It remembers in the database which
  messages it has seen, so each one is notified once. `NotificationsModel` first posts a notification and then records
  the message. An app that is stopped in between posts the same notification again, and loses none.
- **The system's notifications and login items** are behind the protocols `NotificationCenterAccess` and
  `LoginItem`. The folders `Invented/` have the versions for tests and invented data.

### The queue of changes

`TriageKit/Sources/TriageKit/Changes/` keeps what the person did until the server has it:

- `MailStore` stores the changes. `sendAfter` holds a change back, such as for the 30 seconds of a deletion.
- `merge` puts the changes over the state of the server. The list, the counts and the reading pane use the
  result. A sent change still hides the old state of the server, until a later sync has seen the new one.
- `ChangeDelivery` is the only way to add a change, to take it back and to send it. It sends a change after
  one second, a deletion when its hold ends, and everything that is due before each sync. After a problem it
  tries again, at growing intervals.
- `ChangePlan` decides what goes into one request: at most 50 messages of one inbox with the same change.
- When the server rejects a request, `ChangeDelivery` looks for the message that caused it and sends the
  others. The rejected change is removed.

To change messages from a window, use `ActionsModel`, which both apps share. It knows their screens as an
`ActionsScreen`. On the Mac, it also registers the step for Undo in the window's undo manager. A step for a deletion ends when the server accepted the deletion.

Tests use `InventedClock`, which only moves when they say so.

### Moments, polls and shared messages

- **Likes and answers never go into the queue of changes.** They need a connection. A like goes back when the
  server refuses it.
- **An answer to a poll is final.** `MessagePolls` sends it once and never again by itself. When it is unknown
  whether the answer arrived, no other answer is possible until the polls were loaded again.
- **The deadline of a poll** is the sender's wall-clock time marked as UTC. `Poll.deadlineText` formats it so.
- **The first 40 moments** of an inbox and their pictures stay on the device. A moment shows its small picture
  until the large file is needed.
- **Only `SharedMessage` turns a message into something for other apps.** It never reads the recipients or the label,
  because they can name a child or a class. Texts, pictures, PDF files and paper are all made from it.
- **`MessagePages` lays a message out on pages**, dark on white, for printing, PDF files and pictures. `PageDrawing` has
  what differs between the systems.
- **Shared files** get safe names and lie in a temporary folder, which is emptied at each start and at logout.
- Printing needs the entitlement `com.apple.security.print`.
