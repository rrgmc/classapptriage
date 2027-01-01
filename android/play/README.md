# Google Play

Texts for Play Console. Nothing here has been sent. The other form answers are not written yet.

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
