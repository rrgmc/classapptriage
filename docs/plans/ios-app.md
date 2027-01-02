# Plan: Triage for ClassApp, for the iPhone and the iPad

A native iPhone app in Swift with the features of the Mac app, arranged the way other iPhone apps are. It is
being built: see [Milestones](#milestones). The [Mac app](mac-app.md) is the reference for the behavior, and Apple's
[Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines/designing-for-ios)
decide how each feature works on an iPhone. Apple's pages were read on January 1, 2027. Read them again before
a submission.

## Decisions of the owner

Decided on January 1, 2027:

1. **How people get the app.** First only on the owner's own iPhone, installed from Xcode. TestFlight or the App Store
   stays open until I7. Milestones I1 to I6 are the same for every way.

   | Way | What it means |
   |---|---|
   | Only the owner's devices | Install from Xcode. No review. A free account's copy works for [7 days](https://developer.apple.com/support/compare-memberships/) |
   | TestFlight | A build works for [90 days](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/). Up to 100 internal testers, who need a role in the developer's team, or up to 10,000 external ones after a [review](https://developer.apple.com/testflight/) |
   | App Store | Everybody can install it. Apple reviews every version, and can refuse the app for the reasons under [Risks](#risks-in-the-review) |

2. **The name** is that of the other apps: *Triage for ClassApp* and *Triagem para ClassApp*. It can still change
   before a first upload, because Apple's rule on names is strict: see [Risks](#risks-in-the-review). `CLAUDE.md` has
   two reserve names without "ClassApp".
3. **The label under the icon** is *Triage* and *Triagem*, because a Home Screen has little room. The full name is
   used everywhere else.
4. **iPhone only** for now. An iPad can run an iPhone app, and the App Store then asks for no iPad pictures.
5. **Look and wording:** where this plan leaves them open, the milestone chooses, and the owner reviews pictures later.
6. **I6** is split. What needs neither an iPhone nor a real account is prepared for the owner, who does the rest of I6,
   and I7.

Changed on January 2, 2027:

7. **The owner tries the app on an iPad** instead of an iPhone. "iPhone" in the trials below means that iPad.
8. **iOS and iPadOS 17 or later,** because that is the newest system of an older iPad. This replaces iOS 26.
9. **The iPad has a layout of its own,** as the Mac has: see [The iPad](#the-ipad). This replaces decision 4. An App Store
   page then also needs pictures of the iPad.
10. **Every release has the app as an `.ipa` file without a signature,** from `apple/package-ios.sh`. People can only
    install it after they signed it for their own device. TestFlight and the App Store stay open until I7.

## Technical choices

- **SwiftUI, iOS 17 or later.** What came later has a second form for older systems. UIKit only where SwiftUI lacks something.
- **One project.** `ClassAppTriage.xcodeproj` has the targets for the iPhone app and its tests, in `apple/iOS` and
  `apple/iOSTests`, with one folder per feature as in `apple/Mac`.
- **The bundle ID** is that of the Mac app, `com.rrgmc.classapptriage`, with `.debug` for debug builds. Apple wants
  [the same one](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-platforms/) if both apps
  are ever to share one App Store page, and it cannot change after the first upload.
- **Not on Macs.** The App Store offers iPhone apps on Macs with Apple silicon
  [unless the developer turns that off](https://developer.apple.com/help/app-store-connect/manage-your-apps-availability/manage-availability-of-iphone-and-ipad-apps-on-macs-with-apple-silicon).
  Turn it off: the Mac app from GitHub has the same bundle ID.
- **No update check.** `TriageEnvironment.updates` stays nil. TestFlight and the App Store update the app.
- **No server of our own, so no push messages.** A server that looks for messages would need everybody's access
  token. The app promises that the author receives nothing.
- **No widgets, Watch app or Share extension** in the first version.

## What can be shared

### `TriageKit`: all of it

The package holds everything without screens: session, Keychain, storage, sync, queue of changes, rules, search,
polls, moments, files and shared messages. It uses no AppKit and has one `#if os(macOS)`, for the Mac's login
Keychain. `InventedClassApp`, the demo's server, is in the same package. `classapp-lib` and `personal-ai-shared` also
name iOS. Since I1, its tests also pass in an iPhone simulator.

These parts need a change or a check:

| Part | What the iPhone needs |
|---|---|
| `SyncEngine` | Done in I4: a short sync for the background, which loads the lists but not the contents of messages |
| `AppSettings` | Done in I4: *Check in the background*, on or off. iOS does not let the app choose an interval |
| `KeychainTokenStore` | Nothing. The entry is readable [after the first unlock and stays on this device](https://developer.apple.com/documentation/security/ksecattraccessibleafterfirstunlockthisdeviceonly), which background work needs |
| `MailStore`, `FileCache` | Nothing. iOS [encrypts new files until the first unlock](https://developer.apple.com/documentation/uikit/encrypting-your-app-s-files) by default. The stricter levels would stop a background check while the phone is locked |
| The start of the app | Done in I1. The Keychain entry outlives the app when it is deleted, as a test in the simulator showed. A first start without a data folder therefore deletes it: see `FirstStart` |

### `apple/Mac`: part of it, through a new folder

Code that both apps need is in `apple/Shared`, a folder that belongs to both targets. Its types need no `public`, and
its string catalogs keep working. Move a file only when an iPhone screen needs it, in a commit that changes nothing in
the Mac app. [`apple/README.md`](../../apple/README.md#code-for-both-apps) has the rules.

I1 moved what the sign-in, the lists and the demo need: `AppHost`, `DemoSession`, `DemoLogin`, `FilePicture`,
`InventedMode`, and the texts and small views of the account, the lists and the sync. I2 moved what a message needs:
its texts, `Attachment`, `MessageHeaderContent`, `MissingPart`, `ReportCard` and `BodyStyle`. I3 moved `ActionsModel`,
`SearchModel` and their texts. I5 moved `RulesModel`, `MomentsModel`, the poll views, the small views of the moments,
`MessagePages`, and the preparation of shared messages. I4 moved `NotificationsModel` and `SystemNotificationCenter`,
apart from the few lines that open windows. The rest is new or not needed:

| Mac code | For the iPhone |
|---|---|
| The rule editor, the lists of rules and moments | New for iOS, with the shared models and texts |
| `BackgroundChecks` | New for iOS |
| Window, menus, toolbar, Quick Look, sharing, printing, *Open at Login*, `QuietWindows` | New for iOS, or not needed |

## The screens

A [tab bar](https://developer.apple.com/design/human-interface-guidelines/tab-bars) leads to the parts of the app. It
stays visible, and never holds an action.

| Tab | Content |
|---|---|
| Important | The list, with the unread count as a badge |
| Routine | The list. *Mark All Read* and *Delete All* are in the menu of the toolbar |
| Moments | The feed of photos and videos |
| Search | The stored messages of the inbox |

| Screen | What it does |
|---|---|
| Sign-in | Email or phone, password, one-time code. Passwords fill in from the password manager. The note that the app is unofficial, and the small link *Try the demo* |
| List | Sender, summary, label, age, icons, and the rule that matched. Pull to sync. Swipe to mark as read or delete. *Select* for several messages. Touch and hold for the same commands. A line at the top says when something is wrong with the sync |
| Inbox | The title of the lists is a menu with the inboxes, when the account has several |
| Message | Opens from the list. Body with links and pictures, attachments, reports and polls. Toolbar: mark as unread, delete, share, and a menu with *New Rule*, *Print* and *Open in ClassApp Web* |
| Files | Quick Look, which fills the screen with photos and videos, and also plays sound |
| Settings | A sheet from the toolbar: rules, notifications, messages to load, account and logout, About with the privacy policy and the licenses |
| Rules | List and editor, reorder, import, export and reset |
| Session expired | A sheet that asks for the password again and keeps the data |
| Demo | A bar above the tab bar says that the messages are invented, and has *Exit Demo* |

- **Undo:** after a deletion, a bar above the tab bar offers *Undo* until the deletion is sent. That takes 30 seconds,
  and longer without a connection, so the bar can be hidden. With several deletions, the last one comes first. iPhones
  have no Edit menu, so there is no Undo for marking messages as read or unread.
- **Selection:** the commands for the selected messages are in a bar above the tab bar, and a command ends the selection.
- **After a deletion** no other message opens by itself, unlike on the Mac, because an opened message counts as read.
- **Every size:** layouts follow the size of the window and never the model, and turn with the phone. In a wide
  window, the list and the message are side by side. The system says which windows are wide, with their
  [size class](https://developer.apple.com/design/human-interface-guidelines/layout): a large iPhone that lies on its
  side has one, and a smaller one does not.
- **Accessibility:** VoiceOver, the largest text sizes, reduced motion, increased contrast, light and dark mode.

### The iPad

| Window | Layout |
|---|---|
| Landscape | Three columns: the sidebar with the mailboxes of every inbox and the search, the list, and the message |
| Portrait | The list and the message. A button shows the sidebar |
| Next to another app | The tabs of the iPhone, while there is no room for a list and a message side by side |

- **The sidebar** has the unread counts, and the button for the settings.
- **The bars** for the selection, *Undo* and the demo are at the bottom of the list.
- **One window,** because all screens share their state.
- **Not done:** commands for a keyboard, and several windows.

## Offline and background

What works without a connection, and what happens to changes made in two places, is as in the
[Mac plan](mac-app.md#offline). iOS changes the rest:

- **iOS stops the app soon after the person leaves it.** The app therefore syncs when it opens or comes back, when the
  connection returns, and when the person pulls the list.
- **Background checks are not regular.** iOS
  [decides when to run one](https://developer.apple.com/documentation/backgroundtasks/choosing-background-strategies-for-your-app)
  and gives it up to 30 seconds. The app can only name
  [the earliest time](https://developer.apple.com/documentation/backgroundtasks/bgtaskrequest/earliestbegindate).
  A notification can therefore come hours late. The settings say so, and say when the person turned Background App
  Refresh off.
- **A background check** sends the changes that are due, loads the lists, posts the notifications and then ends. It
  needs the mode `fetch`, the identifier of the task in `Info.plist`, and a handler for
  [the end of its time](https://developer.apple.com/documentation/backgroundtasks/bgtask/expirationhandler).
  I4 uses `BGTaskScheduler` and not the `backgroundTask` of SwiftUI. It needs no window, calls a handler when the time is
  over, and tells iOS whether the check went well.
- **Notifications are offered, and iOS asks after a tap.** iOS asks only once, and Apple wants
  [a context that helps people understand why](https://developer.apple.com/documentation/usernotifications/asking-permission-to-use-notifications).
  So a row above the Important messages says what is notified, and *Notify Me* makes iOS ask. *Not Now* hides the row, and
  the settings still offer it.
- **A deletion held for 30 seconds** can still wait when the person leaves. The app asks iOS for a little more time.
  If that is not enough, the deletion stays in the queue and goes out with the next check or start. In the simulator, the
  time was enough also for a deletion just before leaving.

## Milestones

Each one is done when its tests pass, the app builds without warnings, both languages are complete, the screens were
looked at in light and dark mode with invented data, the Mac app's tests still pass, and the documents say what is
true. Each one is merged into `master`.

- [x] **I1. Project and sign-in.** The targets, `apple/Shared`, debug builds with `--invented`, the sign-in with its
  one-time code, the tabs, the lists and the demo.
  *Done when* `TriageKit` passes its tests in an iPhone simulator, CI builds and tests the iPhone app, a change in
  `apple/Mac` alone does not start that job, and the demo opens from the sign-in without any connection.
- [x] **I2. Reading.** The message with its text, pictures, attachments and reports, and reading without a connection.
  *Done when* every invented message opens with the largest text size and in a narrow and a wide window, and stored
  messages open in `--offline`.
- [x] **I3. Actions and search.** Read, unread, delete, selection, swipes, *Undo*, the two commands for all routine
  messages, the state of the sync, and search.
  *Done when* a deletion that was held while the app was closed is sent once, *Undo* works until it is sent, and the
  rejected and offline cases show what happened.
- [x] **I4. Background checks and notifications.** The short sync, the task, the notifications, the badge, and opening
  a message from a notification.
  *Done when* a check started from the debugger notifies each new Important message once, ends early when iOS stops it
  without losing anything, and works on a locked iPhone. Tests check all of this with invented data. A simulator has no
  background checks, so the trials on a real iPhone are part of I6.
- [x] **I5. Rules, moments, polls and sharing.** The remaining screens, and printing.
  *Done when* rules files open in both directions between the iPhone, the Mac and Android, and a shared message names
  no recipient.
- [x] **I8. The iPad and iOS 17.** Columns for a large window, and second forms of what iOS 17 lacks. It comes before I6,
  which needs it.
  *Done when* the tests pass on an iPhone and an iPad, and an open message stays open while the window changes its size.
- [ ] **I6. On a real iPhone or iPad** (the owner). About, licenses, icon, the privacy manifest, the privacy policy for the
  iPhone, and a trial with a real account.
  *Done when* the owner has used it for a week, and wrote down how late notifications came, whether the code and the
  password manager work, and what stays after the app was deleted. I1 to I5 only use invented data.
  - **Done:** About with the licenses, the icon, the privacy manifest, the answer about encryption in `Info.plist`, and
    the privacy policy in both languages.
  - **Left for the owner:** install the app as
    [`apple/README.md`](../../apple/README.md#install-it-on-your-iphone) says, sign in with the real account, use it
    for a week, and write down the points above and those under [Not checked](#not-checked). Do the trials for I4 below.
    Look at the icon on the Home Screen, also in its clear and tinted looks. Read the privacy policy and the answer about
    encryption.

  Trials for I4, with [the commands for the debugger](../../apple/README.md#background-checks):
  - Tap *Notify Me*. iOS asks for the permission, and *Allow* hides the row.
  - Start a check from the debugger after a new Important message arrived. It is notified once, also after a second check,
    and the number on the icon is right. The message is still unread for the sender.
  - Do the same while the iPhone is locked, a few minutes after locking it.
  - End a check early with the second command. The next check notifies what this one missed, and nothing twice.
  - Tap a notification while the app is closed, while it is open, and after the message was deleted in the web app.
  - Read a message that was notified. Its notification leaves Notification Center, and the number on the icon falls.
  - Turn off Background App Refresh, and then the notifications, in the Settings app. The settings of the app say so, and
    their button opens the right page.
  - Restart the iPhone, do not unlock it for some hours, and then unlock it. The app is still signed in, and notifies
    what arrived.
  - Log out. The notifications and the number on the icon are gone.
  - For a week, compare when a message arrived with when it was notified.
- [ ] **I7. Distribution** (the owner), only for TestFlight or the App Store.
  *Done when* the steps under [What the App Store needs](#what-the-app-store-needs) are finished, and Apple has
  answered about the demo mode before the first submission.

I1 comes first, then I2. I3 and I5 can then run side by side. I4 needs I3, because both change the sync.

## What the App Store needs

These parts exist: the demo, the icon, the privacy manifest, the privacy policy, the answer about encryption, and the
texts for the Mac. Nothing was created in Apple's systems.

| What | Facts |
|---|---|
| Membership | A paid one. The Mac app's notarization already uses one |
| The owner creates | The App ID, an *Apple Distribution* certificate, an App Store profile, and the app's record. Xcode can make the first three. None of them goes into the repository |
| Upload | By hand from Xcode at first, which needs no new secrets in GitHub. A job can follow |
| Xcode | [Xcode 26 and the iOS 26 SDK](https://developer.apple.com/news/upcoming-requirements/) or later |
| Version | The tag and the same build number as the Mac app. A second upload of a version needs a higher build number, which the formula does not give |
| Privacy manifest | Done: `iOS/App/PrivacyInfo.xcprivacy`. It is [needed on iOS](https://developer.apple.com/documentation/bundleresources/privacy-manifest-files). The code uses `UserDefaults`, with the reason [`CA92.1`](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitypereasons). A search of the code after I5, also in the two libraries, and of the built app found no other API that needs a reason. Search again after a new library or feature. No tracking, and no collected data |
| Privacy answers | Apple asks what [the developer and partners whose code is in the app](https://developer.apple.com/app-store/app-privacy-details/) can access. Neither gets anything, which points to *Data Not Collected*. Apple's page does not mention an app that only talks to somebody else's service, so the owner confirms it |
| Privacy policy | [A link in the app and in the listing](https://developer.apple.com/app-store/review/guidelines/#5.1.1). Both exist: the link is in About, and the policy names the iPhone in both languages. When people can get the app, remove the sentence that it is still in development |
| Demo | [Guideline 2.1(a)](https://developer.apple.com/app-store/review/guidelines/#2.1) accepts a demo mode only with Apple's prior approval. [`apple/app-store`](../../apple/app-store/README.md) has the draft of the request, for the Mac |
| Texts | As for the Mac, with an iPhone's words. No other mobile platform may be named, [also not in the app](https://developer.apple.com/app-store/review/guidelines/#2.3.10) |
| Pictures | For the iPad too, since I8. At least one, and up to ten in each language. [1206 x 2622 pixels](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/) fits an iPhone 18 Pro. From April 2027, an app built with the iOS 27.1 SDK also needs pictures for the iPhone Duo |
| Age, category | Apple works the rating out from a form. Category as in the Mac app: Education |
| Encryption | `Info.plist` has `ITSAppUsesNonExemptEncryption` with *No*. The app uses the system's HTTPS and Keychain, and SHA-256 for file names, and no encryption of its own. Apple says that [the system's encryption typically needs no documents](https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations). The owner confirms it before an upload |
| For the owner to answer | Content rights: see below |

These rules ask for nothing more. Another way to sign in is
[not required](https://developer.apple.com/app-store/review/guidelines/#4.8) from an app for one service where people
use their account of that service. Deleting an account inside the app is only for
[apps that create accounts](https://developer.apple.com/app-store/review/guidelines/#5.1.1).

### Risks in the review

- **The name.** [Guideline 4.1(c)](https://developer.apple.com/app-store/review/guidelines/#4.1): an app may not use
  another developer's product name in its name or icon without that developer's approval. There is no approval, so
  *Triage for ClassApp* goes against the wording. A reserve name avoids this.
- **The service.** [Guideline 5.2.2](https://developer.apple.com/app-store/review/guidelines/#5.2.2): an app that uses
  another company's service must be specifically permitted by its terms, and show that when Apple asks. ClassApp's
  [terms](https://classapp.com.br/terms?type=noentity) neither permit nor forbid apps of others. Another name does not
  change this. If Apple asks, the owner answers.
- **The demo.** Apple can find the reason for it too weak, and then wants an account.

Each of these can end a submission after all the work on it. That is why the App Store is the last milestone, and why
the app has to be worth building for the owner's own iPhone.

## Not checked

- iOS 17 by hand, and on an iPhone. The app's tests passed on an iPad with iPadOS 17, except those that read files of the
  Mac. The simulators here and in CI have iOS 26 and 27.
- How long a check takes with a real account.
- How often iOS runs the background checks of this app, and whether one that iOS starts itself works. I4 tested them with
  invented data only.
- The real notifications, the real badge and the question of iOS for the permission on an iPhone. The code for them is
  that of the Mac app, and tests use a replacement.
- A start between a restart of the iPhone and its first unlock. The session and the messages cannot be read then. The app
  waits, which a test shows with a replacement of the Keychain.
- Whether a ClassApp password fills in by itself. Apple's automatic way needs a file on the website of ClassApp, so
  people may have to pick the password themselves.
- Whether the SDK for the iPhone Duo is needed earlier, and how the app looks on one. I2 tested the wide window on an
  iPhone 18 Pro Max.
- Whether sound plays while a real iPhone is silent.
- How a message looks on paper from a real printer. I5 tested the pages and the system's preview.
- Whether a real iPhone gives the app enough time to send a deletion that was made just before leaving.
