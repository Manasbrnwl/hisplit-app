# Hisplit

**Track every rupee. Split it in one tap. Settle without asking twice.**

Hisplit (*Hisaab* + *Split*) is a personal money app for India. It captures your spending automatically from bank and UPI SMS on your phone. When a payment was shared, it lets you split it on the spot and settle up over UPI, with repayments matched from the incoming SMS.

It combines two ideas that usually live in separate apps:

| From | What it brings |
|---|---|
| SortMoney-style tracking | On-device SMS parsing, auto-categorisation, self-transfers and card-bill payments set aside so nothing is counted twice |
| Splitwise-style splitting | Groups, equal / amount / share / % splits, running balances, settle up |

…and adds a **daily budget coach**, a **live payment popup** and **Gmail reminders**.

> Status: M1 done. SMS capture, the parser and the Ledger are verified on an Android 15 emulator (inbox import, live SMS, and messages received while the app was closed). Home still runs on demo data until M2.

<p>
  <img src="docs/screenshots/home.png" width="240" alt="Home: over budget, needs-split card, balances">
  <img src="docs/screenshots/sms-access.png" width="240" alt="Ledger before SMS access: three privacy promises">
  <img src="docs/screenshots/ledger.png" width="240" alt="Ledger after import: real spend, not-counted card bill, categories">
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
- [x] Live payment popup: Split / Keep as mine / Dismiss *(in-app, demo data; Android overlay next)*
- [x] Daily budget with over/under state on Home *(demo data)*
- [x] Ledger with source SMS on every entry and category filters *(search later)*
- [ ] Split engine: equal, amounts, shares, %
- [ ] Settle up + incoming-SMS auto-reconcile
- [ ] Gmail reminders with UPI pay link
- [x] Manual cash entries
- [ ] Drive backup / restore, CSV export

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
  features/
    shell/                      App shell and the floating pill navbar
    home/                       Home screen and its state (demo data for now)
    ledger/                     Ledger, SMS access card, transaction detail, cash entry
    payment_popup/              The live payment sheet
android/app/src/main/kotlin/in/hisplit/app/
  SmsReceiver.kt                Incoming SMS → bank sender IDs only → queue + live stream
  SmsBridge.kt                  Pending queue (app-private file), live event sink, sender filter
  MainActivity.kt               Method/event channels: permission, inbox import, drain
docs/play-sms-permission.md     Draft Play Console SMS declaration + data-safety answers
  widgets/pressable.dart        Press feedback + primary ink button
test/                           Parser, self-transfer, money and budget/split tests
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
- New message formats: add a case to `test/sms_parser_test.dart` first, then adjust `lib/sms/sms_parser.dart`.

## Design system

The look is light, polished fintech: Inter, a `#F2F2F4` background with white 24–28px cards, black pill buttons, electric blue `#2130E8` for highlights, and green/red reserved strictly for money in/out and under/over budget. The live payment popup is the one dark, glowing moment. Every colour is a semantic token with a light and a dark value; widgets never use raw hex for theme colours.

Craft rules: touch targets ≥ 48dp, text contrast ≥ 4.5:1, a pressed state on everything tappable, and motion that switches off when the system's reduce-motion setting is on.

## Roadmap

| Milestone | Scope |
|---|---|
| **M0** | Scaffold, design tokens, local DB, Home + live popup on demo data ✅ |
| **M1** | Android SMS capture + parser (banks/UPI, self-transfer and card-bill handling), Ledger screen, manual entry ✅ |
| M2 | Android overlay popup, daily budget nudges and celebrations |
| M3 | Friends and groups, split engine, balances, settle up, incoming-SMS auto-reconcile |
| M4 | Gmail reminders (OAuth on device), share-sheet fallback; start Google OAuth verification |
| M5 | Drive backup/restore, CSV export, privacy policy, Play data-safety form, closed beta |
| M6 | iOS: manual + notifications + Account Aggregator capture |

## Privacy

Messages are parsed on the device and never uploaded. OTPs and personal texts are skipped. Hisplit never moves money: settling up hands off to the user's own UPI app. Reminders are never sent automatically.

## License

Copyright © 2026 Hisplit. All rights reserved.
