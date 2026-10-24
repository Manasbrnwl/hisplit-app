# Hisplit

**Track every rupee. Split it in one tap. Settle without asking twice.**

Hisplit (*Hisaab* + *Split*) is a personal money app for India. It captures your spending automatically from bank and UPI SMS on your phone. When a payment was shared, it lets you split it on the spot and settle up over UPI, with repayments matched from the incoming SMS.

It combines two ideas that usually live in separate apps:

| From | What it brings |
|---|---|
| SortMoney-style tracking | On-device SMS parsing, auto-categorisation, self-transfers and card-bill payments set aside so nothing is counted twice |
| Splitwise-style splitting | Groups, equal / amount / share / % splits, running balances, settle up |

…and adds a **daily budget coach**, a **live payment popup** and **Gmail reminders**.

<img src="docs/icon-preview.png" width="480" alt="Hisplit icon: a coin split in two">

> Status: M5 built and running on a real phone. Track spending from SMS, split bills with friends, Gmail reminders with a UPI pay button, upcoming bills from reminder SMS, day-by-day analytics, Drive backup, and on-device learning from your corrections. Closed beta steps: [docs/closed-beta.md](docs/closed-beta.md).

Screenshots from a real phone (OnePlus Nord CE5, dark mode), with names and account digits blurred. The live popup, "All sorted", a friend's ledger, the reminder and SMS access are from the emulator with made-up people.

<p>
  <img src="docs/screenshots/home.png" width="240" alt="Home: today's spend against the budget, owed and owe tiles, upcoming bills card">
  <img src="docs/screenshots/ledger.png" width="240" alt="Ledger: real spend this month, money in, not counted transfers and card bills">
  <img src="docs/screenshots/insights.png" width="240" alt="Insights: spend by category with a filter per bank account">
</p>
<p>
  <img src="docs/screenshots/daily.png" width="240" alt="Day by day: 30 days of spending against the daily budget, averages, highest day">
  <img src="docs/screenshots/bills.png" width="240" alt="Upcoming bills: card dues, premiums and EMIs read from SMS, paid ones matched">
  <img src="docs/screenshots/people.png" width="240" alt="People: what's coming back, balances, groups">
</p>
<p>
  <img src="docs/screenshots/split.png" width="240" alt="Split a bill: who paid, pick a group or people, how to split">
  <img src="docs/screenshots/settings.png" width="240" alt="Settings: Drive backup, CSV export, Teach Hisplit">
  <img src="docs/screenshots/privacy.png" width="240" alt="Your privacy: what Hisplit reads and skips, when data leaves the phone">
</p>
<p>
  <img src="docs/screenshots/alerts.png" width="240" alt="Budget and alerts: daily budget, popup minimum, nudges, keep running">
  <img src="docs/screenshots/live-popup.png" width="240" alt="Live popup over another app when a payment SMS lands (emulator)">
  <img src="docs/screenshots/sorted.png" width="240" alt="All sorted after a split (emulator)">
</p>
<p>
  <img src="docs/screenshots/person.png" width="240" alt="A friend's ledger with the reminder card (emulator)">
  <img src="docs/screenshots/reminder.png" width="240" alt="Review the reminder email before it goes (emulator)">
  <img src="docs/screenshots/sms-access.png" width="240" alt="Ledger before SMS access: three privacy promises (emulator)">
</p>

## Product decisions

| Decision | Choice |
|---|---|
| Platforms | Android first, iOS next (Flutter, one codebase) |
| Backend | **None for the MVP.** Local-first: all data stays on the phone. Friends don't need the app. Shared multi-member groups come in v2 via Firebase/Supabase as a sync layer. |
| SMS capture | Apply for Google Play's SMS permission exception and launch through closed testing |
| Reminders | In the MVP: sent from the user's own Gmail, from the device (`gmail.send`), reviewed before every send. Share-sheet fallback. |
| Backup | The user's own Google Drive (hidden app folder) or a locked export file |
| App ID | `in.hisplit.app` |

Design references:
- Product & UX spec: https://claude.ai/artifact/GvNsWcUsv3wS5odqpLnENv
- Clickable prototype (approved look): https://claude.ai/artifact/E4Dk9JQCzas5rcn671ZqLz

## MVP features

- [x] SMS auto-capture, parse and categorise (Android)
- [x] Live payment popup over other apps (Android overlay) and in-app; Split / Keep as mine / Dismiss
- [x] Daily budget on real data; nudge on crossing it, note at 11:59 pm when under; user-set popup minimum
- [x] Ledger with source SMS on every entry and category filters *(search later)*
- [x] Split engine: equal, amounts, shares, %, exact to the paisa; you paid or a friend paid
- [x] Settle up, and incoming UPI credits auto-matched to whoever owes you (by UPI ID or unique name), with undo
- [x] Reminders from your own Gmail (send-only scope), reviewed before sending, itemised, with a UPI pay button; share-sheet fallback
- [x] Manual cash entries
- [x] Drive backup / restore (private app folder), CSV export, privacy screen

## Tech stack

| Concern | Choice |
|---|---|
| UI | Flutter 3.29, Material 3 with a custom token layer (`lib/theme/tokens.dart`) |
| State | Riverpod 3 (`Notifier`) |
| Local DB | Drift (SQLite) via `drift_flutter` |
| Fonts | Inter via `google_fonts` (to be bundled as an asset before release so the app works fully offline) |
| Money | Integers in **paise**, formatted with Indian grouping (`lib/core/money.dart`) |
| Android-only pieces (planned) | Kotlin `BroadcastReceiver` + foreground service for SMS, `SYSTEM_ALERT_WINDOW` overlay for the popup, via platform channels |

## Project structure

```
lib/
  main.dart                     App entry, light + dark themes
  core/money.dart               Paise type and ₹ formatting
  theme/
    tokens.dart                 Semantic colours (light/dark), spacing, radii, motion
    app_theme.dart              ThemeData built from the tokens
  data/db/database.dart         Drift schema: transactions, people, groups, splits,
                                settlements, reminders (+ generated database.g.dart)
  data/ledger_repository.dart   SMS → ledger rows: dedupe by hash, self-transfer pass
  data/providers.dart           Riverpod providers, SMS permission + sync controller
  sms/
    sms_parser.dart             Bank/card/UPI SMS parser (pure Dart, unit-tested)
    self_transfer.dart          Rules for money moving between the user's own accounts
    sms_channel.dart            Bridge to the Android receiver and inbox
    sample_sms.dart             Fictional bank alerts for debug builds
  core/today.dart               Today's spend, budget state and split suggestion (pure, tested)
  core/split_math.dart          Split a bill exactly: equal / amounts / shares / % (pure, tested)
  core/balances.dart            Who owes whom from splits and repayments (pure, tested)
  core/repayment_match.dart     Match an incoming credit to the friend who owes it (pure, tested)
  data/splits_repository.dart   People, groups, splits, settlements, auto-reconcile
  data/settings_repository.dart Daily budget and alert settings
  platform/alerts_channel.dart  Bridge to the native popup, nudges and permissions
  features/
    shell/                      App shell, pill navbar, native sync and launch actions
    home/                       Home screen on real ledger data
    alerts/                     Budget & alerts settings sheet
    people/                     People tab, a friend's ledger, add person/group, settle up
    split/                      Split screen and the "All sorted" moment
    ledger/                     Ledger, SMS access card, transaction detail, cash entry
    payment_popup/              The live payment sheet
android/app/src/main/kotlin/in/hisplit/app/
  SmsReceiver.kt                Incoming SMS → bank sender IDs only → queue + live stream
  SmsBridge.kt                  Pending queue (app-private file), live event sink, sender filter
  QuickParse.kt                 Minimal native SMS read for the popup and nudges while the app is closed
  PaymentOverlay.kt             The live popup drawn over other apps (SYSTEM_ALERT_WINDOW)
  Budget.kt                     Today's running spend, budget nudges, the 11:59 pm alarm
  MainActivity.kt               Method/event channels: SMS, alerts, permissions, launch actions
docs/play-sms-permission.md     Draft Play Console SMS declaration + data-safety answers
  widgets/pressable.dart        Press feedback + primary ink button
test/                           Parser, self-transfer, money, budget, split maths, balances and matching tests
```

## Getting started

Prerequisites: Flutter 3.29+ (Dart 3.7), the Android SDK (API 35), **JDK 17** for Gradle, and a device or emulator. Android Studio's bundled Java is too new for this Gradle version, so point Flutter at JDK 17: `flutter config --jdk-dir "<path to jdk-17>"`.

```bash
git clone https://github.com/Manasbrnwl/hisplit-app.git
cd hisplit-app
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # regenerate Drift code after schema changes
flutter run
```

Checks:

```bash
flutter analyze
flutter test
```

### Testing SMS capture

- **Debug builds** show a flask button on the Ledger that loads fictional bank alerts, so the Ledger can be tried without a phone or permission.
- **Emulator:** send a fake bank SMS with `adb emu sms send VM-HDFCBK "Sent Rs.250.00 From HDFC Bank A/C *4821 To CHAI POINT On 24/10/26 Ref 429812345600"`. The sender must contain letters; numeric senders are treated as personal texts and ignored.
- New message formats: add a case to `test/sms_parser_test.dart` first, then adjust `lib/sms/sms_parser.dart` (and `QuickParse.kt` if the popup should see it).
- **Live popup:** grant "Display over other apps" (Android 11+ opens the full app list; tap Hisplit), go to the home screen, then send a debit SMS of at least the popup minimum. The popup auto-dismisses after 15 seconds.

### How the pieces stay in sync

The Dart ledger is the source of truth. Native code only keeps a best-effort "spent today" so the popup and the nudge work while the app is closed; every time the app opens or the ledger changes, it sends the ledger-accurate total and the settings back to native (`AlertsChannel.syncBudget`).

## Design system

The look is light, polished fintech: Inter, a `#F2F2F4` background with white 24–28px cards, black pill buttons, electric blue `#2130E8` for highlights, and green/red reserved strictly for money in/out and under/over budget. The live payment popup is the one dark, glowing moment. Every colour is a semantic token with a light and a dark value; widgets never use raw hex for theme colours.

Craft rules: touch targets ≥ 48dp, text contrast ≥ 4.5:1, a pressed state on everything tappable, and motion that switches off when the system's reduce-motion setting is on.

## Roadmap

| Milestone | Scope |
|---|---|
| **M0** | Scaffold, design tokens, local DB, Home + live popup on demo data ✅ |
| **M1** | Android SMS capture + parser (banks/UPI, self-transfer and card-bill handling), Ledger screen, manual entry ✅ |
| **M2** | Android overlay popup, daily budget nudges and celebrations, Home on real data ✅ |
| **M3** | Friends and groups, split engine, balances, settle up, incoming-SMS auto-reconcile ✅ |
| **M4** | Gmail reminders (OAuth on device), share-sheet fallback ✅ · Google OAuth verification still to start |
| **M5** | Drive backup/restore, CSV export, privacy policy, Play data-safety form ✅ · closed beta: see [docs/closed-beta.md](docs/closed-beta.md) |
| M6 | iOS: manual + notifications + Account Aggregator capture |

## Privacy

Messages are parsed on the device and never uploaded. OTPs and personal texts are skipped. Hisplit never moves money: settling up hands off to the user's own UPI app. Reminders are never sent automatically.

## License

Copyright © 2026 Hisplit. All rights reserved.
