# Google Play: Data safety form

Answers for Play Console → App content → **Data safety**, matching what the
app actually does (see `lib/core/privacy_policy.dart`). Re-check against the
form when submitting: Google rewords it from time to time.

## How data leaves the phone

| Path | What | Where to | When |
|---|---|---|---|
| Drive backup | The whole database: transactions, original alert SMS text, people (names, UPI IDs, emails), groups, splits, settings | User's own Google Drive, hidden app folder (`drive.appdata`) | Only after the user taps **Back up now**; then daily on app open (can be turned off) |
| Gmail reminder | One email the user reviewed: friend's email, amount, itemised bills, the user's UPI ID | Sent from the user's own Gmail (`gmail.send`) to the friend | Each time the user taps **Send** |
| Share sheet | CSV export or reminder text | Whatever app the user picks | Each time the user shares |

There is **no Hisplit server**, no analytics SDK, no ads SDK, no crash reporter.

## Section 1: Data collection and security

| Question | Answer |
|---|---|
| Does your app collect or share any of the required user data types? | **Yes** (backup and reminders transmit data off the device) |
| Is all of the user data collected by your app encrypted in transit? | **Yes** (HTTPS to Google APIs only) |
| Do you provide a way for users to request that their data is deleted? | **Yes**: Settings → Backup → *Delete backup from Drive*; uninstall clears the phone |

## Section 2: Data types

Declare as **collected**, **not shared**, **optional** (the user chooses backup / reminders), purpose **App functionality**:

| Category | Type | Why |
|---|---|---|
| Financial info | Purchase history; Other financial info | Ledger in the backup; amounts in reminders |
| Messages | SMS or MMS | Original alert text is kept with each entry and included in the backup |
| Messages | Emails | Reminder emails the user writes and sends from their Gmail |
| Personal info | Name; Email address; Other info (UPI ID) | Friends the user adds, included in the backup and in reminders |

Not shared: transfers happen only on a user action the user expects (backup, sending a reminder),
to the user's own Google account, which Play's form exempts from "sharing".

**Not collected:** location, contacts list, photos, audio, files, calendar, app activity,
web history, device IDs, health, and SMS that never leave the phone (only the user's own
backup carries alert text).

## Section 3: Security practices

- Data encrypted in transit: **Yes**
- Users can request deletion: **Yes**
- Independent security review: **No**
- Committed to the Families policy: **No** (not directed at children)

## Privacy policy URL

Host `docs/privacy.html` (generated from the in-app text by `dart run tool/privacy_html.dart`)
on a public HTTPS URL and use it in both Play Console and the Google OAuth consent screen.
Fill in the support email in `lib/core/privacy_policy.dart` first.
