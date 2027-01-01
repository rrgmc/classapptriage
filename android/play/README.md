# Google Play

Texts, pictures and answers for Play Console. Nothing here has been sent. Only the answer about access is
written: data safety, content rating, ads and age are missing.

## Bundle and key

Each release has `classapptriage-v<version>.aab`. Upload that file, not the APK. `check-bundle.sh` makes the
release fail when the bundle is not signed with the key of the APK.

**Choose the key before the first open testing or production release.** Google makes a new key for a new app
unless you [give it yours](https://support.google.com/googleplay/android-developer/answer/9842756).

| Choice | Result |
|---|---|
| Your key, the one of the APK | The copies from GitHub and from Google Play can update each other |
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
sign-in details in English that always work and can be used again. They do not mention a demo mode.

**Risk:** Google may reject the app because `demo` is not an account of the real service. The fixed login
gives the form details that work, but the instructions say openly what it is.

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
> account. "Exit demo" returns to the sign-in. I cannot give you an account: only schools create them, and mine
> contains private messages and photos of children.

Before sending, the developer checks the reason in the last sentence: nobody else has confirmed it.

Play Console may limit the length of the instructions. Check the field before pasting.
