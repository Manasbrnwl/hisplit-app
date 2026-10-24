# Gmail reminders: Google Cloud setup

Hisplit sends reminders through the Gmail API straight from the phone, using
the `gmail.send` scope only (send, never read). There is no Hisplit server.
Google needs to know which app is asking, so this is a one-time setup.

Until it's done, "Connect Gmail and send" fails with a clear message and
"Share another way" still works.

## 1. Project and API
1. Go to <https://console.cloud.google.com/> and create a project, e.g. `hisplit`.
2. **APIs & Services → Library** → enable **Gmail API**.

## 2. OAuth consent screen (Google Auth Platform)
1. **Branding**: app name `Hisplit`, your support email, developer contact email.
2. **Audience**: User type **External**, publishing status **Testing**.
   Add every Gmail address that will test the app under **Test users** (max 100).
3. **Data access**: add the scope `https://www.googleapis.com/auth/gmail.send`.

In Testing mode Google shows an "unverified app" screen at sign-in. Tap
**Continue**. Test-user tokens expire after 7 days, so expect to reconnect weekly.

## 3. Android OAuth client
**Clients → Create client → Android**:

| Field | Value |
|---|---|
| Package name | `in.hisplit.app` |
| SHA-1 (debug key on the dev machine) | `BB:A4:03:8F:09:E5:DE:56:D4:60:10:31:04:BE:6E:30:C7:63:F9:F8` |

Print a fingerprint yourself:

```sh
keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android -keypass android
```

Add a second Android client later for the **release** key, and a third for
the **Play App Signing** key (Play Console → Setup → App signing).

No client ID goes into the code: Google Play services matches the package
name and signing key.

## 4. Going public
`gmail.send` is a *sensitive* scope. Before leaving Testing:
- Publish a privacy policy and home page on a domain you own.
- Submit for verification with a short screen recording of the reminder flow
  (review screen → consent → sent email).
- Verification usually takes a few days to a few weeks. No security assessment
  is needed for `gmail.send` because it isn't a *restricted* scope.
