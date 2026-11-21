# Google Play — declaration answers to copy and paste

Everything the Play Console asks, with the answer to paste into it. Keep this
file as the record of what was submitted, so a later submission can be made
consistent with the first one.

Policy pages to re-check before each submission, because Google rewords them:
- [Use of SMS or Call Log permission groups](https://support.google.com/googleplay/android-developer/answer/10208820)
- [Preview: Use of SMS or Call Log permission groups](https://support.google.com/googleplay/android-developer/answer/17225965)

---

## The claim to lead with, and the one not to make

Hisplit's strongest, **true** statement:

> **Every message is read and parsed on the device. Hisplit has no server and
> no account, so message contents are never transmitted to Hisplit or to any
> third party.**

Use that wording. It is accurate, and it is the thing reviewers care about.

**Do not write "no data ever leaves the device" or "everything is local."**
It is not true any more and it would make Declaration 1 false:

| Leaves the phone | What | To where | When |
|---|---|---|---|
| Drive backup | The whole database, including the original alert SMS text, people, UPI IDs, emails | The **user's own** Google Drive, hidden app folder | Only after the user turns backup on |
| Gmail reminder | Friend's email, amount, itemised bills, the user's UPI ID | Sent from the **user's own** Gmail to that friend | Only when the user taps Send on a reviewed email |
| Share sheet / CSV | Export the user chose | Whatever app the user picks | Only on a share action |

The honest framing, which is still strong:

> **Nothing is sent anywhere automatically, and nothing is ever sent to
> Hisplit.** The only data that can leave the phone is a backup the user
> switches on, into their own Google Drive app folder, and a reminder email
> they read before sending from their own Gmail. There is no Hisplit server,
> no analytics SDK, no advertising SDK and no crash reporter.

### Why "the user has to act" does not make it local

It is a fair point and it wins something real, but not this:

- **It does win "not shared".** The Data safety form exempts "transferring
  user data to a third party based on a specific user-initiated action, where
  the user reasonably expects the data to be shared". Backup and reminders are
  exactly that, so **not shared** is the correct answer there. Play's User Data
  policy likewise says a user-initiated transfer is not a sale.
- **It does not win "nothing leaves the device".** *Collect* is defined as
  "transmitting data from your app off a user's device". The definition turns
  on the transmission, not on who triggered it.
- **The close FAQ does not fit us.** For apps that let users upload to Drive
  or Dropbox, nothing need be declared *if the app never collects or accesses
  the data*. Hisplit's backup is the app's own database, which the app plainly
  accesses. That carve-out is for a pass-through file picker.
- **The practical risk is the real one.** A reviewer reads the declaration and
  then opens the app. Settings shows *Back up now* and *Back up daily*. A claim
  that nothing leaves the device is contradicted by the app's own screen, and
  the finding then is not loose wording but an untrue declaration.

---

## Form: SMS and call log permissions

### Q1. Core functionalities — "What functionalities in your app require SMS and call log permissions?"

Tick **one** box:

- [x] **SMS-based money management**
- [ ] SMS-based financial transactions and related activity — **do not tick.**
      That category is for apps that *conduct* transactions (UPI verification).
      Hisplit never sends an SMS and never moves money; claiming it risks the
      whole declaration.

Leave every other box unticked. Hisplit is not a default SMS, Phone or
Assistant handler and does not back up, archive, screen calls or sync devices.

> Note: "SMS-based money management" is a **temporary exception** to the rule
> that only a default SMS handler may hold these permissions. It is granted
> where the permission enables the core function and **no alternative method
> exists**. That is why the answer below leads with the absence of an
> alternative rather than with what the app does.

### Q2. Instructions for review (500 characters max — this is 485)

```
Hisplit builds an Indian user's spending ledger from bank and UPI alerts, so no expense is typed. There is no alternative source: banks here send these alerts only by SMS, and Account Aggregator is not real-time.

Native code restricts access to alphanumeric bank sender IDs (e.g. VM-HDFCBK); messages from phone numbers are never read. OTPs, offers and requests are discarded.

Parsing is on-device, no server. The app cannot send SMS or move money, and manual entry works without it.
```

### Q3. Video instructions (URL)

Marked optional; in practice a declaration without one is usually rejected.
Upload an unlisted YouTube video or a shared Drive link, then paste the URL.

Shot list, in order:

1. Fresh install, open the Ledger — the disclosure card with the three promises.
2. Tap **Allow SMS access** → the system permission dialog → Allow.
3. The ledger fills. Open a row → **"The SMS this came from"**, showing the original text.
4. A self-transfer and a card-bill payment, both marked **Not counted**.
5. A new bank SMS arrives → it appears in the ledger.
6. **A personal SMS and an OTP do not appear anywhere in the app.**

Shot 6 is the most persuasive one: it answers the reviewer's actual worry.

### Q4. Declarations (tick all four)

| # | Statement | Why it is true for Hisplit |
|---|---|---|
| 1 | The information in this form is accurate and true | True as written above. It would **not** be true with "nothing leaves the device". |
| 2 | Only use approved permissions for approved uses; re-declare on change | Permissions are used only to build the ledger. Re-declare if that changes. |
| 3 | Data used only to deliver and improve app functionality; only sold, shared or transferred to third parties for critical features | Nothing is sold or shared. Transfers go to the **user's own** Google account, on their action, for backup and reminders. |
| 4 | Clearly disclose SMS use and get consent per the prominent disclosure requirement | `lib/features/ledger/sms_access_card.dart` states all three promises **before** the system prompt, with "Add a cash expense instead" beside it. |

---

## Reusable answers for follow-up questions

### "Why do you need READ_SMS and RECEIVE_SMS?"

```
RECEIVE_SMS delivers a bank alert the moment it arrives, which is what lets Hisplit show the payment and offer to split it on the spot. READ_SMS imports the last 90 days once, so a new user's ledger is not empty on day one.

Both are limited to alphanumeric bank sender IDs. The app has no other source of transaction data: Indian banks publish real-time alerts only by SMS.
```

### "How do you prevent access to personal messages?"

```
The filter is in native code, before any message reaches the app's logic: a sender whose address contains no letters is treated as a personal conversation and dropped. Bank alerts in India always come from alphanumeric sender IDs such as VM-HDFCBK or JM-PNBSMS-S.

Within bank messages the parser also discards one-time passwords, promotional offers, payment and collect requests, failed or reversed transactions, and reward-point balances. None of them is stored.
```

### "Where is the data stored and who can access it?"

```
In a private database in the app's own storage on the device, which no other app can read. There is no Hisplit server and no Hisplit account, so nobody at Hisplit can see any of it.

Data leaves the device only on an explicit user action and only to the user's own Google account: an optional backup to their own Drive app folder, and a reminder email they review before sending from their own Gmail. Uninstalling the app deletes everything on the device.
```

### "What happens if the user denies the permission?"

```
The app works without it. Expenses can be added by hand, and bills can still be split and settled. The ledger simply does not fill itself. The permission is requested from one screen, after the disclosure, and can be refused or revoked at any time.
```

### "Is the SMS data shared with third parties?"

```
No. It is not sold, not shared and not transferred to any third party. There is no analytics SDK, no advertising SDK and no crash reporting. The only transmissions are to the user's own Google Drive and the user's own Gmail, both optional and both started by the user.
```

---

## Before submitting

- [ ] Privacy policy is live on a public HTTPS URL and matches these answers
- [ ] The contact address on the privacy policy is one that actually receives mail
- [ ] Data safety section completed to match [play-data-safety.md](play-data-safety.md)
- [ ] `SYSTEM_ALERT_WINDOW` (the live payment popup) can be justified if asked
- [ ] The build under review contains the disclosure card and manual-entry fallback
