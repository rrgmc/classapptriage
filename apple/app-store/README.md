# Mac App Store

Texts and pictures for App Store Connect. Nothing here has been sent. The privacy, age, category, encryption
and rights answers are not written yet.

## Listing

`listing/<language>` has the texts. Apple's limits are 30 characters for
[`name.txt` and `subtitle.txt`](https://developer.apple.com/help/app-store-connect/reference/app-information/app-information),
and 170 for `promotional-text.txt`, 4,000 for `description.txt` and 100 bytes for `keywords.txt`
([version information](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information)).
`wc -c` counts bytes:

```sh
for f in apple/app-store/listing/*/*.txt; do printf '%s ' "$f"; python3 -c 'import sys; print(len(open(sys.argv[1], encoding="utf-8").read().strip()))' "$f"; done
```

The subtitle and the keywords must not name ClassApp, and no text may name another mobile platform (guidelines
[2.3.7 and 2.3.10](https://developer.apple.com/app-store/review/guidelines/#2.3)).

| Field | Value |
|---|---|
| Privacy policy, English | <https://rrgmc.github.io/classapptriage/privacy.html> |
| Privacy policy, Portuguese | <https://rrgmc.github.io/classapptriage/privacy-pt-BR.html> |
| Support URL | <https://github.com/rrgmc/classapptriage/issues>. Apple wants a page that leads to contact information: the developer decides whether this is enough |
| Copyright | The developer fills it in |
| Screenshots | `screenshots/<language>`, 2880x1800, in the order of their numbers |

Every school, person and message in the pictures is invented. To take them again, with a debug build:

```sh
bash apple/app-store/screenshots.sh "apple/DerivedData/Build/Products/Debug/Triage for ClassApp.app"
```

## Request to accept the demo mode

[Guideline 2.1(a)](https://developer.apple.com/app-store/review/guidelines/#2.1) asks for a demo account.
It accepts a built-in demo mode only when legal or security obligations prevent an account, with Apple's
prior approval, and when the demo shows all features. Apple does not say how to ask. The closest way is an
[App Review appointment](https://developer.apple.com/distribute/app-review/), before the first submission.

Check before sending:

- The reason below is a fact about the service, and not a law or a contract. Apple can find it too weak.
- Three statements come from the developer, and nobody else has checked them: only schools create accounts, the
  developer has only a personal account, and that account holds private messages and photos of children.
- The text does not say whether ClassApp permits the app. If Apple asks, the developer answers.

> Subject: Request to use a built-in demo mode in place of a demo account
>
> Hello,
>
> I am preparing a Mac app, Triage for ClassApp, for its first submission. Before I submit it, I would like to
> ask for your approval of its built-in demo mode, under guideline 2.1(a).
>
> The app is for parents. It shows the messages that a school sends them through the ClassApp service, and
> separates the important ones from the routine ones. It is unofficial and is not affiliated with ClassApp.
>
> I cannot give you an account. People do not create accounts for themselves: a school adds the families of its
> students. The only account I have is my own. It contains private messages and photos of children, including
> other families' children, and I must not share them.
>
> The app therefore has a demo mode with an invented school, people and messages. To open it, choose "Try the
> demo" on the sign-in screen, or sign in with the login "demo" and the password "demo". These open the demo
> inside the app. They are not a ClassApp account.
>
> The demo uses the same screens and code as the app with an account. You can read, search, mark and delete
> messages, edit the rules, answer polls, open attachments, view and like photos and videos, and share
> messages. A new message arrives after about 30 seconds and shows a notification. The demo makes no network
> connection.
>
> These parts need the real service, so the demo does not show them: the sign-in itself, with its one-time
> code, and the links that open a message on the ClassApp website.
>
> Do you accept this demo mode for the review? If you need anything else, such as a video, please tell me.

## Notes for the reviewer

> This app is unofficial. It is not affiliated with ClassApp.
>
> No account is needed to review it. On the sign-in screen, choose "Try the demo" below the form, or sign in
> with the login "demo" and the password "demo". Both open a demo inside the app. They are not a ClassApp
> account.
>
> The school, people, messages and pictures in the demo are invented. The demo makes no network connection. A
> bar at the bottom of the window says so, and "Exit Demo" there returns to the sign-in screen.
>
> What to try:
> 1. Select a message under Important or Routine. The sidebar also has Moments, with photos and videos.
> 2. Answer the poll in "Poll: which day is best for the science fair?".
> 3. Open the attachments of "Field trip to the park: permission slip and packing list".
> 4. Mark messages as read, delete one, and undo it.
> 5. Open Settings to change the rules that decide which messages are important.
> 6. Wait about 30 seconds after the demo starts. A new message arrives, with a notification if you allow them.
>
> Not in the demo, because they need the real service: the sign-in with its one-time code, and "Open in ClassApp
> Web".

If Apple approved the demo mode before the submission, add the date and the number of the case.
