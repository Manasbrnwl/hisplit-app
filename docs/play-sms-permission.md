# Google Play: SMS permission declaration (draft)

Hisplit requests `READ_SMS` and `RECEIVE_SMS`. These are restricted permissions, and "personal finance SMS parsing" is not one of Play's default allowed uses, so publishing requires an approved **Permissions Declaration Form** in Play Console (App content → Sensitive app permissions). Until approval, ship through **closed testing** only.

This is a working draft of what to submit. Review it against the current policy page before sending: https://support.google.com/googleplay/android-developer/answer/10208820

## Core functionality

> Hisplit is a personal expense tracker for Indian users. Its core feature is building the user's spending ledger automatically from the transaction alerts their bank, card issuer and UPI apps send by SMS, so the user never types an expense. Without SMS access the app's primary purpose (automatic tracking, and matching repayments from friends to split balances) cannot work; users are offered manual entry as an alternative.

## Why SMS and not another API

> Indian banks deliver real-time transaction alerts by SMS; there is no other on-device source for them. The RBI Account Aggregator framework is not real-time and requires a licensed partner, so it cannot power the live "you just paid" experience.

## How the data is handled

- Messages are parsed **on the device only**. Nothing is uploaded; the app has no backend.
- Only messages from **alphanumeric sender IDs** (e.g. `VM-HDFCBK`) are read. Messages from phone numbers, i.e. personal conversations, are skipped in native code before they reach the app.
- **OTPs, offers, balance alerts and payment requests are discarded** by the parser and never stored.
- The app is **read-only**: it cannot send SMS and cannot move money. Settle-up opens the user's own UPI app.
- Stored data stays in app-private storage. Backups go only to the user's own Google Drive app folder, if they turn backups on.
- The user is told all of this **before** the system permission dialog (Ledger → "Track spending automatically"), and can use the app without granting it.

## Demo video checklist

1. Fresh install → Ledger shows the explanation card with the three promises.
2. Tap "Allow SMS access" → system dialog → allow.
3. Ledger fills from the last 90 days. Open a row → "The SMS this came from" shows the original text.
4. Show a self-transfer and a card-bill payment marked "Not counted".
5. Receive a new bank SMS → it appears in the ledger.
6. Show that a personal SMS and an OTP do **not** appear.

## Data safety form (Play Console)

| Question | Answer |
|---|---|
| Data collected | SMS and call logs → SMS (processed on device, **not collected**: never leaves the device) |
| Data shared | None |
| Encrypted in transit | Not applicable (no transmission) |
| User can request deletion | Yes: uninstalling or clearing app data deletes everything |
