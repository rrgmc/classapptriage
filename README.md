# Triage for ClassApp

<img src="docs/icon.png" alt="Triage for ClassApp icon" width="128" height="128">

*Triagem para ClassApp* in Portuguese. Until version 0.10 it was named *ClassApp Triage*.

Apps that sort a [ClassApp](https://www.classapp.com.br) school-communication
inbox into **Important** and **Routine** messages using editable rules. They
can then mark routine messages as read or delete them in bulk, so only what
matters is left.

> **Unofficial.** This project is not affiliated with, endorsed by or
> supported by ClassApp. It uses the same undocumented GraphQL endpoint as
> the ClassApp web app (reverse-engineered, see the [API notes](https://github.com/rrgmc/classapp-lib/blob/master/docs/API.md)),
> which can change or break at any time. Use at your own risk, with your own
> account.

## Platforms

| Platform | Status | Source |
| --- | --- | --- |
| Android 8.0+ | Available | [`android/`](android) ([README](android/README.md)) |
| macOS 26+ | Available | [`apple/`](apple) ([README](apple/README.md)) |
| iOS and iPadOS 17+ | In development, only without a signature | [`apple/`](apple) ([README](apple/README.md#install-it-from-a-release)) |

The [releases](https://github.com/rrgmc/classapptriage/releases/latest) hold an `.apk` file for
Android and a `.dmg` file for the Mac. Releases after 1.0.0 also have an `.ipa` file for the iPhone and the iPad. It
has no signature, so iOS only installs it after you
[sign it with your own Apple Account](apple/README.md#install-it-from-a-release).

## Privacy

The [privacy policy](https://rrgmc.github.io/classapptriage/privacy.html)
([português](https://rrgmc.github.io/classapptriage/privacy-pt-BR.html)) has the details.

You log in with your own ClassApp credentials. The apps talk only to ClassApp's
servers, the hosts that serve message attachments and, to check for updates, GitHub.
That check runs once a day, sends only the app's name and version, and can be turned
off in each app. A copy from Google Play does not do it. The apps never save the password. There is no analytics or tracking.

- **Android:** the session token is stored, encrypted on the device. Messages are not
  stored. Pictures that were shown stay in a cache until you log out.
- **Mac:** the session token is stored in the Keychain. The app also keeps the
  loaded messages, pictures and attachments on the Mac, so that you can read them
  without a connection. They stay in the app's own folder, outside of backups, until
  you log out.

## Docs

The API client and the rule engine are libraries of their own, in
[`rrgmc/classapp-lib`](https://github.com/rrgmc/classapp-lib), which also documents them:

- [`docs/API.md`](https://github.com/rrgmc/classapp-lib/blob/master/docs/API.md): the ClassApp
  web API.
- [`docs/TRIAGE.md`](https://github.com/rrgmc/classapp-lib/blob/master/docs/TRIAGE.md): rule
  semantics and the portable JSON rules format (rules files can be moved between
  platforms).

## License

[MIT](LICENSE)

## Author

Rangel Reale <realerangel@gmail.com>
