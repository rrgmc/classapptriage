# Google Play

Texts, pictures and answers for Play Console. The answers follow Google's pages, the forms in Play Console and the
code as they were on January 1, 2027. Check them again when the app sends or stores something else. A question about
permission, rights or trademarks has no answer here: the developer answers it.

## Bundle and key

Each release has `classapptriage-v<version>.aab`. Upload that file, not the APK. `check-bundle.sh` makes the
release fail when the bundle is not signed with the key of the APK.

**Choose the key before the first open testing or production release.** Google makes a new key for a new app
unless you [give it yours](https://support.google.com/googleplay/android-developer/answer/9842756).

| Choice | Result |
|---|---|
| Your key, the one of the APK (choose this) | The copies from GitHub and from Google Play can update each other |
| Google's key | A person must uninstall one copy before installing the other, and signs in again |

A copy that Google Play installed never looks for updates on GitHub: see `updates/InstallSource.kt`.

## Listing

`listing/<language>` has the texts. Google's [limits](https://support.google.com/googleplay/android-developer/answer/9859152)
are 30 characters for `title.txt`, 80 for `short-description.txt` and 4,000 for `full-description.txt`:

```sh
for f in android/play/listing/*/*.txt; do printf '%s ' "$f"; python3 -c 'import sys; print(len(open(sys.argv[1], encoding="utf-8").read().strip()))' "$f"; done
```

| Field | Value |
|---|---|
| Privacy policy, English | <https://rrgmc.github.io/classapptriage/privacy.html> |
| Privacy policy, Portuguese | <https://rrgmc.github.io/classapptriage/privacy-pt-BR.html> |
| Icon | `icon-512.png` |
| Feature graphic | `graphics/<language>/feature-graphic.png` |
| Phone screenshots | `screenshots/<language>`, in the order of their numbers |

The sizes follow Google's [rules for graphics](https://support.google.com/googleplay/android-developer/answer/9866151).
Every school, person and message in the pictures is invented. Alternative texts:

| Picture | English | Portuguese |
|---|---|---|
| `1-important` | List of important school messages, with sender and label | Lista de recados importantes da escola, com remetente e etiqueta |
| `2-routine` | List of routine messages, with buttons to mark all as read or delete them | Lista de recados de rotina, com botões para marcar todos como lidos ou excluir |
| `3-message` | A message about a field trip, with a picture and an attachment | Um recado sobre um passeio, com imagem e anexo |
| `4-poll` | A poll from the school with three answers | Uma enquete da escola com três respostas |
| `5-rules` | The rules that decide which messages are important | As regras que decidem quais recados são importantes |
| `6-moments` | Photos that the school published | Fotos que a escola publicou |

To make them again: `bash make-graphics.sh` for the icon and the banners, and for the screenshots, with a
release build and an emulator that does not have the app:

```sh
python3 android/play/screenshots.py emulator-5554 android/app/build/outputs/apk/release/ClassAppTriage-0.0.0-release.apk
```

## Access for reviewers

Google's pages on [sign-in details](https://support.google.com/googleplay/android-developer/answer/15748846)
and on [preparing for review](https://support.google.com/googleplay/android-developer/answer/9859455) ask for
sign-in details in English that always work and can be used again. They do not mention a demo mode, but the form in
Play Console names demo accounts and a "guest mode" as valid.

**Risk:** Google may still reject the app because `demo` is not an account of the real service. The form has a box to
confirm that the details give full access. The instructions therefore say what the demo is and what it lacks.

In *App content*, *App access*, choose that parts of the app are restricted, and add:

| Field | Answer |
|---|---|
| Name | Built-in demo |
| Username | `demo` |
| Password | `demo` |

Instructions:

> The app is unofficial and is not affiliated with ClassApp. The login "demo" with the password "demo" opens a
> demo inside the app with invented messages. It is not a ClassApp account. "Try the demo" on the sign-in
> screen does the same. The demo makes no network connection. It uses the same screens as the app with an
> account. It lacks only the real sign-in with its one-time code, and the links that open a message on ClassApp's
> website. "Exit demo" returns to the sign-in. I cannot give you an account: only schools create them, and mine
> contains private messages and photos of children.

Before sending, the developer checks the last sentence, which nobody else has confirmed: only schools create accounts,
and the account holds private messages and photos of children.

Play Console may limit the length of the instructions. Check the field before pasting.

## Forms

"Confirm" marks an answer that is a judgment, or a fact that only the developer knows.

| Form | Answer | Reason |
|---|---|---|
| Privacy policy | The addresses under *Listing* | The sign-in screen and *About* link it too |
| Ads | No | The app has no advertising code |
| Advertising ID, if asked | Not used | The release manifest has no `AD_ID` permission |
| Access for reviewers | Part of the app is restricted | See *Access for reviewers* |
| Content rating | Yes to online content, no to everything else | See *Content rating* |
| Target audience | 18 and over | See *Age* |
| Data safety | Data is collected, none is shared (confirm) | See *Data safety* |
| [Health](https://support.google.com/googleplay/android-developer/answer/14738291) | No health features | The app shows what a school sends, and has no function for health |
| [Financial features](https://support.google.com/googleplay/android-developer/answer/13849271) | No financial features | A message can have a charge. The app only says so, and leaves the payment to ClassApp's website |
| Government app | No (confirm) | The developer is a person, and the app is not made for an authority |
| News | No | The app publishes no news |
| Special permissions | None to declare | The release manifest has no permission for SMS, calls, location, contacts, files or a type of foreground service |
| AI label for pictures, if asked | Yes for the icon and the banner, no for the screenshots | The screenshots show the real app |
| Category | Communication (confirm) | The app shows and sorts messages. Education and Parenting would also fit |
| [Contact email](https://support.google.com/googleplay/android-developer/answer/9859152) | The developer chooses it | Required, and everyone sees it on the store page |

Google's pages do not show the forms for government and news apps, so their wording was not checked.

## Data safety

[Google's definitions](https://support.google.com/googleplay/android-developer/answer/10787469) decide the answers:

- **Collected** is data that the app sends off the phone, whoever receives it. The app sends data to ClassApp, so
  "no data collected" would be wrong, although the developer receives nothing.
- **Shared** is data that goes to another organization. Data that a person sends by a specific action, and expects to
  be sent, is an exception. A person signs in to ClassApp to use it, so the answer is no.

**Confirm the answer about sharing.** Google does not describe an app for the service of somebody else. The hourly
check for new messages also sends the account's number without a tap. The cautious choice is to declare the same types
as shared too, for the same purposes. The store page then says that the app shares data.

| Question | Answer | Reason |
|---|---|---|
| Does the app collect or share the listed types of data? | Yes | It sends the types below to ClassApp |
| Is all of it encrypted in transit? | Yes | Requests go to `https://web.classapp.com.br`. Android blocks connections without encryption, and the app turns `http` pictures into `https` |
| Ways to create an account | The app creates no accounts | It has a sign-in, no sign-up and no link to one |
| Accounts from outside the app | Yes, of the type *Other*, with the text below (confirm) | See the facts to confirm under *Access for reviewers* |
| Can people ask for their data to be deleted? | No | The developer has no data to delete. Logging out deletes the session and the pictures on the phone. ClassApp and the school decide about theirs |

The text about accounts from outside the app:

> The user's school sets up their ClassApp account. This app can't create accounts.

Declare these types as collected. None of them is processed only for a moment, because ClassApp keeps them.

| Type | What it is | Required | Purposes |
|---|---|---|---|
| Personal info: Email address | The login, when it is an email | Yes | App functionality, Account management |
| Personal info: Phone number | The login, when it is a phone number | Yes | App functionality, Account management |
| Personal info: User IDs | The number of the account or the child's inbox, in most requests | Yes | App functionality, Account management |
| App activity: Other actions | Read, unread and deleted messages, poll answers and likes | Yes | App functionality |

Do not declare these:

| Type | Reason |
|---|---|
| Password, one-time code, access token | The form has no type for them. They go to ClassApp only, and the privacy policy describes them |
| Messages, photos, videos, files | The app receives them and never uploads one. *Share* hands them to an app that the person chooses |
| Name, contacts, calendar | The app sends none of them |
| Location | The app has no permission for it. It sends the time zone, which Google does not list |
| Crash logs, diagnostics, device IDs | The app has no library that reports them |
| Rules | They stay on the phone. They leave it only when a person exports or shares them |
| Data to GitHub | A copy from Google Play does not look for updates there |

**Not settled:** Android's Credential Manager offers to save the password through Google's libraries
`play-services-auth` and `googleid`. [Google's list](https://developers.google.com/android/guides/play-data-disclosure)
says that its base libraries collect nothing, but does not name these two. The app gives them the login and the
password only for the password manager, and the person must accept.

[Account deletion](https://support.google.com/googleplay/android-developer/answer/13327111) is required of apps in which
people create accounts, or that send them to a sign-up. This app does neither.

## Content rating

The questionnaire computes the ratings, and ClassInd gives the one for Brazil. It asks for an email address for the
rating authorities. A wrong answer can get the app removed
([rules](https://support.google.com/googleplay/android-developer/answer/9859655)).

Category: the one for all other apps, not games or social networks. The names are in Play Console only.

| Subject | Answer | Reason |
|---|---|---|
| Online content | Yes | The app shows messages, pictures and files that it loads from ClassApp, and that are not part of the download |
| Violence, sex, strong language, drugs, gambling | No | The app has no such content of its own. It shows what a school sends |
| [Exchange of content between people](https://support.google.com/googleplay/android-developer/answer/6161115) | No | Google asks whether people freely exchange content they made. Here they read, answer polls and like, and cannot write anything |
| [Social network or forum](https://support.google.com/googleplay/android-developer/answer/6159973) | No | It is not the purpose of the app |
| [Shows a person's location to others](https://support.google.com/googleplay/android-developer/answer/6161128) | No | The app has no location |
| [Digital purchases](https://support.google.com/googleplay/android-developer/answer/6161125) | No | The app sells nothing |

Google's pages name neither likes nor polls. If the form asks whether people can interact in any way, answer yes: a
like is visible to others.

## Age

Choose **18 and over** only, because the app is for parents and guardians.
[Google's page](https://support.google.com/googleplay/android-developer/answer/9867159) describes the groups:

| Choice | What it means |
|---|---|
| 18 and over | An app for adults. It is not a content rating, so the app can still be rated for everyone. Younger people can still install it |
| 18 and over, with *Restrict Minor Access* | People that Google takes for minors cannot find or install it |
| Also 16-17 or 13-15 | The app must suit them too. Some countries count them as children, and then the rules for children can apply |
| Also under 13 | The [Families policy](https://support.google.com/googleplay/android-developer/answer/9893335) applies: limits on data and libraries, and laws on children's privacy |

Leave *Restrict Minor Access* off.
[Google requires it](https://support.google.com/googleplay/android-developer/answer/16302250) for gambling, dating, and
anonymous or random chat, and this app has none of these. It would also keep out a parent whom Google takes for a minor.

**Risk:** Google can reject an app for adults whose store page looks made for children. The pictures show drawn
landscapes and no children or cartoon figures.

## Before production

A personal developer account created after November 13, 2023 needs a
[closed test](https://support.google.com/googleplay/android-developer/answer/14151465) with at least 12 people for 14 days
in a row. The developer checks the date of the account.
