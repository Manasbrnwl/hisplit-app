# Upgrade plan

Seven phases, in order. Each one is finished only when it is built, the test
suite is green, and it has been exercised on the real device with real data.
Then the next one starts.

Device for verification: OnePlus Nord CE5 (CPH2717), Android 16, over USB.

---

## Phase 1 — The popup and the notification, in sync

**Reported:** the popup only appears when the phone is on the home screen, not
over another app. And when the popup has already been answered, the
notification still arrives.

**Known so far:** `SYSTEM_ALERT_WINDOW` is granted and `appops` shows it was
used, so the overlay does fire sometimes. The app is already on the device
idle whitelist, so this is not doze. `PaymentOverlay.showNow` swallows the
failure and logs "popup refused by the system", which is what to look for.

- [ ] Reproduce live with logcat while another app is in front
- [ ] Make the overlay survive being started from the background on ColorOS,
      or state plainly that the OEM forbids it and fall back to the
      notification
- [ ] One answer per payment: answering the popup cancels the notification,
      and answering the notification dismisses the popup
- [ ] The notification posts only when the popup could not be shown, or was
      not answered before it closed
- [ ] Verify on the device with a real bank SMS

## Phase 2 — Every permission asked for on open

- [x] One gate shown when the app opens, listing only what is missing: SMS,
      notifications, display over other apps, battery unrestricted
- [x] Each row says what it is for in the user's terms and grants in place
- [x] Dismissible, never blocking: the app still works with none of them
- [x] Re-checks on resume, so returning from Settings updates it

Verified on the device: with notifications turned off the gate listed that one
ask and nothing else, Allow opened the system dialog in place, and granting it
turned the sheet into "Everything is set up" without a relaunch. Note that adb
cannot revoke permissions on this ColorOS build (`SecurityException:
REVOKE_RUNTIME_PERMISSIONS`), so permission states have to be changed through
Settings by hand.

## Phase 3 — Categories the user manages

Categories are a hard-coded `enum SpendCategory` today, so this is a schema
change, not a screen.

- [x] Categories become rows: id, name, colour, archived
- [x] Seed from the current nine on migration; existing rows keep working
- [x] Add, rename, recolour, archive; never hard-delete one that is in use
- [x] Merchant learning and envelopes follow a renamed category

The enum stays as the parser's classification target, because the keyword
rules are written against those nine ids and a rename must not stop the
parser working. Everything else now goes by id: transactions, envelopes,
merchant learning, insights and the CSV. A rename changes only the row's
name, so nothing is migrated and every spend follows it.

Verified on the device against the real ledger (447 payments): renaming
"Food & dining" to "Khana" carried through the Ledger rows, its filter chip,
the Insights tiles and the screen-reader summary, with all 64 spends and
their amounts unchanged, and the mark went from FD to KH and back.

## Phase 4 — Plans the user manages

- [x] Envelopes: add a category limit, edit, remove, carry forward
- [x] Goals: edit name, target and date after creation
- [x] Month plan: set expected income by hand when inference is wrong

Every write this needed already existed in `PlanRepository` and nothing
called it. The work was the controls, plus `carryForwardCount` so the offer
can state a real number before the user agrees to it.

Also here, found while testing on the device: a category added by mistake
with nothing filed under it can be removed outright. Archiving is right for
one with history; for one with none it would leave clutter for ever.

Verified on the device: added a "Rent" category, budgeted it from the Plan
screen at ₹15,000, saw it join the envelopes at ₹0 / ₹15,000, and removed
it again — the limit went with it.

## Phase 5 — Backup every week

- [x] Frequency: off / daily / weekly, replacing the daily-only switch
- [x] Says when the last backup ran and when the next one is due
- [x] Warns when a backup is overdue or has never run

The schedule is a pure module with its own tests, because the interesting
parts — when the next one is due, when late becomes a problem — are
arithmetic the UI should not be doing.

Verified on the device: Off / Daily / Weekly all save, the card reads
"Backed up 1 h · next in 6 days" on weekly and refuses to promise a next
one when off, and `backup_auto` is now written explicitly rather than left
to a default. The overdue warning is covered by unit tests only: triggering
it on the device would mean tampering with the real backup record.

## Phase 6 — Analytics

- [x] Where the money went: by category, by payment type (bank, card, UPI,
      cash), by merchant, and over time
- [x] Every breakdown is tappable through to the transactions behind it
- [x] Filters compose: period, account, category, payment type

Payment type is not stored: it is read back out of the message the same way
the amount was, so a better rule improves every row already in the ledger
with no migration.

Verified on the device against 447 real payments: Card 70%, UPI 29%, Cash
1%, Bank <1%. Filtering to Card and then to Food & dining narrowed every
breakdown together and showed that all card food spending runs through one
card. "Show all 23 payments" opened a list headed "23 payments on Food &
dining, by Card · this month" whose total matched the breakdown exactly.

## Phase 7 — Transparency and warnings

- [x] Every computed figure can say where it came from
- [x] Warnings: over budget, bill due, goal slipping, forecast shortfall,
      SMS access off, backup overdue, parser skipped something
- [x] One place listing everything the app currently cannot answer, and why

Verified on the device: the Home card named the worst thing, the screen
listed four real warnings ranked urgent-first, and the inbox scan found six
messages the rules could not read.

Home deliberately states no count. It is composed without that inbox scan,
so any total it gave would be short of the list it opens.

