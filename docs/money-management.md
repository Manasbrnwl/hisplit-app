# Money management — design for approval

> Status: **design, not built.** Covers category budgets, savings goals, an income
> allocation plan and a cashflow forecast as one module, plus the schema, pure-core
> and screen work needed to build it.

## 1. The gap

Hisplit today answers two questions well:

- *What happened?* — the SMS ledger, Insights, day-by-day.
- *What's left today?* — the daily budget.

It cannot answer the question that makes an app a money **manager**:

> *Can I afford this, and am I on track?*

The daily budget is the tell. `AlertSettings.dailyBudget` defaults to ₹1,200 and is a
number the user typed. It does not know that an HDFC Life premium of ₹3,295 falls in
three days, that ₹97,634 of last month was self-transfers, or that the user wants
₹40,000 put aside by March. It is a guess wearing the costume of a budget.

Everything needed to replace that guess with a true number is already on the device.

## 2. Phase A — the human

### A1. Job story

> **When** money lands in my account and I don't know how much of it is already
> promised, **I want to** see what is genuinely mine to spend, **so I can** spend it
> without the background guilt and still hit the things I am saving for.

**The four forces**

| Force | In this product |
|---|---|
| **Push** | The daily budget is invented. It ignores bills, goals and what I owe friends, so I don't trust it and I ignore it back. |
| **Pull** | A spendable number that is *actually true*, because the app already reads every rupee in and out. Nothing to type. |
| **Anxiety** | (1) Setting up a budget is a chore I'll abandon in a week. (2) It will nag and shame me. (3) Promising money to a goal means not having it when I need it. (4) A confidently wrong forecast is worse than no forecast. |
| **Habit** | Open the bank app, look at the balance, guess. |

**Every anxiety gets a named design answer** — this is the part of the module that
matters most, because each one is a reason people delete budgeting apps in week two.

| Anxiety | Design answer |
|---|---|
| "Setup is a chore" | **The plan builds itself.** Every envelope is proposed from the user's own median of the last three months, which the ledger already has. The plan exists, fully populated, before the user touches a control. Setup is *editing*, never *entering*. |
| "It will nag me" | Nudges stay opt-in and reuse the existing `nudgesEnabled` switch. Over-budget never scolds: it states the number and offers the recovery figure ("₹310 a day for the remaining 9 days keeps the month"). No red until a commitment is genuinely at risk. |
| "My money gets locked in a goal" | Goals are **soft**. Hisplit never moves money — it cannot, and shouldn't pretend to. A goal is a claim on the plan, and "use this goal's money" is one unguilted tap that restates the new date rather than warning you. |
| "The forecast will lie to me" | The forecast always shows its basis ("from 23 bank messages · balance read 2 h ago"), and when the inputs are too thin it **refuses to forecast** and says which input is missing. A visible abstention buys more trust than a confident number. |

### A2. Audience pack

India / UPI · money (high-anxiety) · daily user. Binding consequences:

- ₹ with Indian grouping — already handled by `lib/core/money.dart`.
- Money stated **exactly** wherever it is a commitment. Rounding is allowed only in
  comparative prose, where paise are noise (see §6, the Insights fix).
- Calm, plain tone. No fear-based urgency, no streaks, no confetti over a paid bill.
- Targets ≥48dp, body ≥16px, reduce-motion honoured (`context.reduceMotion` exists).
- Fully offline — already true, and this module adds no network call.
- Inter has **no Devanagari**. If a Hindi UI is ever on the table, this module's copy
  is where it bites first. Pair with Noto Sans Devanagari at that point.

### A3. Trust map

What must the user believe before they will act on the number?

| Belief needed | Design answer |
|---|---|
| "This number knows about my bills" | The commitment bar names them: `3 bills · ₹6,240` is a tappable segment, not a footnote. |
| "It isn't counting money I haven't got" | Income still expected is shown as a **separate, labelled** line and excluded from safe-to-spend by default. Same for money friends owe you. |
| "It's reading my actual account" | Balance, its timestamp, and the account it came from, on the forecast card. |
| "I can change my mind" | Every limit and goal is editable inline; changing one restates the consequence immediately, before confirming. |
| "It won't move my money" | A permanent one-line statement on the Plan screen: *Hisplit never moves money. These are plans, not transfers.* |

## 3. Phase B — structure

### B1. The flow, with the peak and the end marked

```
          ┌─────────── first run ───────────┐
          │  Plan builds itself from your   │   ★ PEAK
          │  own last 3 months              │
          └────────────────┬────────────────┘
                           v
Home ──────────────► Plan ──────┬──► Envelope detail
(safe to spend)   (the month)   ├──► Goal detail
      │                         └──► Forecast detail
      │                                   │
      │                                   v
      │                          "You won't make it       ▲ NEGATIVE PEAK
      │                           to the 30th"
      v
Month-end wrap ─────────────────────────────────────────  ■ END
"You kept ₹4,120 of your plan. Bike fund is 2 months away."
```

- **Peak — the self-built plan.** The emotional moment is not a chart; it is opening
  Plan for the first time and finding it already correct. *Because people abandon
  anything that starts with a blank form.*
- **End — the month-end wrap.** People judge a whole month by how it ended (peak–end
  rule). A wrap that reports what was *kept*, and moves each goal's date closer, is
  what makes someone open the app again on the 1st.
- **Negative peak — the shortfall day.** Gets the negative-peak playbook: what
  happened, your money is safe, here is the one number that fixes it, one button.

### B2. One job per screen

| Screen | Exists so that the user can… | Primary action |
|---|---|---|
| **Plan** (new tab) | see and adjust what this month's money is already promised to | Adjust a limit |
| **Envelope detail** | judge one category's limit against its real history | Set the limit |
| **Goal detail** | see whether a goal is on time, and retime it honestly | Add to goal / change date |
| **Forecast detail** | find out whether the month survives, and what to cut if not | Trim the plan |
| **Month-end wrap** | close the month and carry the result forward | Start next month |

### B3. Content strategy — what earns a place

1. **Needed for the job:** safe-to-spend, commitments, each envelope's spent/left,
   each goal's progress and date, the forecast's low point.
2. **Resolves the top anxiety:** the basis line under every computed number, the
   "never moves money" statement, the recovery figure instead of a scold.
3. **A reason to return:** the number genuinely changes every day, and the month-end
   wrap is a dated event. That is enough — no streaks, no badges, no score.
4. Nothing else. No promo cards, no tips carousel.

### B4. Thumb map

Reading content in the middle, adjustments in the bottom third, title and rare
actions at the top.

```
┌─────────────────────────────┐
│ Plan            November  v │  title + period (top, rare)
│                             │
│ ┌─────────────────────────┐ │
│ │ Safe to spend today     │ │  <- the one number
│ │ ₹740                    │ │     (middle, reading zone)
│ │ ₹18,400 free this month │ │
│ │ ███████▓▓▓▓▓░░░░░░░░░░  │ │  <- commitment bar (signature)
│ │ Spent  Promised  Free   │ │
│ └─────────────────────────┘ │
│                             │
│ Promised                    │
│  Bills       3 · ₹6,240   › │  tappable segments, each one
│  Goals       2 · ₹8,000   › │  explains a part of the bar
│  Friends         ₹1,200   › │
│                             │
│ Envelopes                   │
│  Food & dining  ₹2,100/4,000│  <- auto-filled from SMS
│  ████████░░░░░░░░░░         │
│  Travel         ₹5,600/5,000│
│  ████████████████▓▓  over   │
│                             │
│ ┌─────────────────────────┐ │
│ │     Adjust the plan     │ │  <- primary, thumb zone
│ └─────────────────────────┘ │
│  Home   Plan  Spend  People │  <- nav (see §7 constraint)
└─────────────────────────────┘
```

## 4. Phase C — point of view

The visual direction is **inherited, not reinvented**: `lib/theme/tokens.dart` is the
approved system and this module adds no new look. Three adjectives it must keep:
**calm, exact, unjudging** — and one it must never be: **gamified**.

### The signature element — the commitment bar

Insights already owns the ring. The Plan screen gets a single horizontal bar that
divides the month's money three ways:

```
████████████▓▓▓▓▓▓▓▓▓░░░░░░░░░
 Spent        Promised    Free
```

One bar, three meanings, readable in half a second — the module's whole thesis in one
object. *Because people grasp a divided whole far faster than three separate numbers.*
Boldness is spent here; everything else on the screen stays quiet.

**Colour:** `good`/`bad` stay reserved for money in/out and under/over budget, so the
bar uses `ink` (spent), `brand` (promised) and `surfaceMuted` (free), each with a text
label beneath it — hue never carries the meaning alone.

### One new token pair

The module needs a third state between fine and over: **tight**. Today the palette has
only `good` and `bad`, which forces "you have 4 days of slack" to render as alarm red.

| Token | Light | Dark | Use |
|---|---|---|---|
| `warn` | `#B26A00` | `#F0B354` | tight, at-risk, nearly over |
| `warnSoft` | `#FFF0D6` | `#3A2A12` | its background |

Both to be contrast-checked (≥4.5:1 on `surface` for text, ≥3:1 for a bar segment)
before landing, and added to `HisplitColors` with the existing light/dark/`lerp`
treatment.

## 5. Phase D — behaviour

### The number, defined exactly

```
available_now       = latest known balance across tracked accounts   (from SMS)
committed_remaining = unpaid bills due this month
                    + goal contributions still owed this month
                    + what you owe friends
free_this_month     = available_now − committed_remaining
safe_to_spend_today = max(0, free_this_month) ÷ days left in month
```

Two deliberate exclusions, both anxiety-driven:

- **Income still expected is not added.** It gets its own line: *"₹52,000 salary
  usually lands on the 1st — not counted yet."*
- **Money friends owe you is not added.** Shown as *"₹1,200 could come back."*

*Because people treat probable money as certain money and overspend against it* — and
because the cost of being wrong here is a missed commitment, which is exactly the
negative peak this module exists to prevent.

### States — designed, not assumed

| State | Treatment |
|---|---|
| **Loading** | Skeleton matching the bar and rows. Never a spinner over the number. |
| **Empty** (fresh install) | "Hisplit needs about a month of messages to plan with. It has 6 days." — plus what it can already see. |
| **Thin data** (<30 days) | The plan builds, but every proposed limit is marked *estimated* and the forecast abstains. |
| **Over-committed** | The negative peak. Plain statement, money-is-safe line, the recovery figure, one button to trim. |
| **No balance found** | Forecast abstains and names the account that never sends a balance, rather than silently guessing. |
| **Goal missed** | Restate the new achievable date. No red, no apology. |

### Motion

Through the gate in the skill's `motion.md`:

- The commitment bar fills **once** per session on first open, ≤300 ms,
  `Motion.easeOut`. Low-frequency, and the fill *is* the explanation.
- Envelope rows do **not** animate — high-frequency and scrolled past, so motion
  there is noise.
- Editing a limit cross-fades the consequence line (150 ms); no layout animation.
- All of it off under `context.reduceMotion`.

### Copy rules

Sentence case. Buttons name the outcome ("Set the limit", not "Save"). Money exact.
Errors state the fact and the fix. The word **"promised"** means committed money on
every screen — one word, one meaning, all the way through.

## 6. Also in this pass — the three-screen polish

Folded in, since the plan changes two of these screens anyway:

- **Insights** — `_centerSub` renders *"₹26,771.72 more than last month"*. Paise in a
  comparison are noise: round comparative prose to the rupee.
- **Home** — the Activity section is mostly dead space when empty, and both owed/owe
  tiles read ₹0 with no guidance. The real fix is the headline becoming the *derived*
  safe-to-spend instead of a typed-in budget.
- **People** — the strongest object on the screen, the brand gradient card, is spent
  on an empty state (₹0, "Nobody owes you right now"). An empty state should be
  quiet; the card should earn its boldness only when there is a balance to show.

**Correction to my earlier read:** I said the pill navbar cuts off the Insights
category grid. It doesn't. All three screens reserve `bottom: 120` and the floating
nav needs ~96dp, so the padding is correct — what the screenshot shows is cards
passing behind the translucent pill mid-scroll, which is the intended behaviour of a
floating nav. No change needed there.

## 7. Build plan

### Schema — v5 → v6

```dart
// new
class Envelopes      // category, limitPaise, month, proposed vs userSet
class Goals          // name, targetPaise, targetDate, createdAt, archivedAt
class GoalDeposits   // goalId, amountPaise, at, txnId?
class MonthPlans     // month, expectedIncomePaise, buckets, closedAt

// altered
Transactions.balanceAfterPaise  // nullable int
```

`if (from < 6)` adds the four tables and the column — the same pattern as the
existing `from < 5`. `backup_controller.dart` already guards on `currentSchema`, so
backup and restore follow for free.

### Balance extraction

`lib/sms/balance_parser.dart` — pure Dart, the mirror of the existing
`_balanceContext` guard: where the parser currently *rejects* a number because it
follows "Avl Bal", this reads exactly that number. Because `rawSms` is retained on
every row, **the whole history can be backfilled in one pass** — so the forecast is
accurate on day one instead of a month from now.

### Pure core (unit-tested, no Flutter import)

`core/envelopes.dart` · `core/goals.dart` · `core/forecast.dart` ·
`core/safe_to_spend.dart` · `core/month_plan.dart`

Follows the precedent of `split_math.dart` and `balances.dart`: arithmetic pure and
tested, widgets do no maths.

### Screens

`features/plan/` — plan_screen, envelope_sheet, goal_screen, forecast_screen,
month_end_wrap — plus the Home headline rewrite and the two polish fixes.

### Tests

`test/envelopes_test.dart`, `goals_test.dart`, `forecast_test.dart`,
`safe_to_spend_test.dart`, `balance_parser_test.dart` — including the abstention
cases, which are the ones that protect trust.

### One structural constraint to decide

A fourth tab does not fit the current nav. `PillNavBar._tabWidth` is a fixed 96dp; at
360dp screen width the pill has ~316dp inside, and after the divider and the add
button that leaves **~265dp for four tabs — about 66dp each**. That works only with
short labels, which means renaming **Insights → "Spend"**. The alternative is making
tab width flexible and letting the labels size themselves.

## 8. Open questions

1. **Month boundary** — calendar month, or a salary-day cycle (payday to payday)?
   Payday cycles are truer for salaried users and more work to build.
2. **"Spend" rename** — acceptable, or keep "Insights" and make the nav flexible?
3. **Goal deposits** — purely notional, or matched to real self-transfers into a
   savings account, which the self-transfer pass already detects?
4. **Month-end wrap** — a screen the user lands on, or a notification on the 1st?

---

## 9. As built — where the code differs from this design

Built and running on device (OnePlus Nord CE5, Android 16). 162 tests pass,
`flutter analyze` clean.

| Design said | Built as | Why |
|---|---|---|
| `warn` = `#B26A00` (light) | **`#9A5B00`** | `#B26A00` measures 4.24:1 on white, under the 4.5:1 floor. `#9A5B00` is 5.4:1 on surface, 4.8:1 on `warnSoft`. |
| Five core files (`envelopes`, `goals`, `forecast`, `safe_to_spend`, `month_plan`) | **`month.dart`, `envelopes.dart`, `goals.dart`, `plan.dart`, `month_wrap.dart`** | The forecast and safe-to-spend are one computation over one set of inputs; splitting them would have meant two types holding the same fields. |
| Money stated exactly everywhere | **Derived rates round to the rupee** | On device, `₹1,017.97 safe to spend`, `₹73.33 a day` and `₹2,07,665.86 short` all read as noise. Spendable figures floor (never overstate); measured averages round to nearest. Exact amounts — balance, free, promised — keep their paise. |
| Insights renamed to "Spend" for a 4th tab | **Flexible tab widths** | Chosen over the rename: `PillNavBar` now divides the pill between however many tabs there are. |
| Goal deposits matched to self-transfers | **Notional, with confirmation intended** | `GoalDeposits.txnId` exists for a confirmed match; auto-assigning a self-transfer would contradict "Hisplit never moves money" and would guess wrong with two goals open. |

### Not yet verified

- **The v5 → v6 migration.** Written to the existing `from < N` pattern but never
  run against a real v5 database: the device's data was lost before it could be,
  and a host-side Drift migration test needs a `sqlite3` native library this
  machine does not have. **Restoring a v5 Drive backup is the thing that exercises
  it** — `checkBackupFile` accepts any schema at or below current, swaps the file
  in whole, and Drift migrates on reopen.
- **The month-end notification.** `MonthEndReceiver` is registered and scheduled,
  and the wrap text is parked with native whenever the plan changes, but the
  alarm itself fires at 9 am on the 1st and has not been observed.
