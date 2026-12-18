# DravrPlan

The plan domain of the Dravr companion app: the athlete's two plan reads, their models, the days
they describe, the words the Today surfaces show, and the observable `PlanStore` the screens render
from, and the observable `TodayStore` the strip and the sheet read. It depends on `DravrAPI` (requests, the session), `DravrFoundation` (logging) and
`DravrStrings` (the catalogue's words), and has no UI. Plan logic is the
server's: the package decodes what the server sends and never re-derives it.

| Area | Types |
|---|---|
| Reads | `PlanReading` (boundary), `PlanClient` (live, over `SessionManager`), `PlanEndpoints` |
| Answers | `TrainingPlanResponse` (`GET /api/me/training-plan`), `CalendarResponse` (`GET /api/me/calendar`) |
| The season | `PlanCard`, `GoalRace`, `PlanFlavour`, `PlanPhase`, `PlanWeek`, `PlanDate` |
| A day of the plan | `PlanDay`, `PlanStep`, `PlanFueling`, `FuelingWithheld`, `DayEvidence`, `TemplateValues`, `DayEdit`, `SessionAddress` |
| Open vocabularies | `PlanPhaseKind`, `RacePriority`, `EvidenceKind` and the other `RawRepresentable` structs: a value this build does not know keeps its spelling |
| Dates | `CivilDate`, `CalendarSpan`, `PlanClock` (boundary), `SystemPlanClock` (live), `PlanFormat` (a civil date, a span, a length and a distance in the reader's locale, a date always worded in UTC) |
| What a day holds | `CalendarDay`, `PlanDayLookup`, `PlanSnapshot` (the season and one week's calendar) |
| Day and week | `DayPlan` (no plan, uncovered, rest or sessions), `WeekPlan` (no plan, silent or covered), `WeekPaging` (how far the Week view pages: back to the week the server's workout history starts in, on to the plan's last week, this week alone with no plan; and `PlanCard.firstDeferredWeek`, the week a card's held-back weeks start on), `SessionBlock` and `SessionStructure` (a session's steps as single steps and sets, and its planned length) |
| Words | `PlanWords`: the strip's line, a session's line and facts, a step's figure, a recorded workout's line and start time, the notes of a day, a week's heading, its empty state and the line saying once where the workout history starts, resolved in the reader's locale. `PlanCardWords`: the plan card of a reply, from the goal race and the season's phases to a week's heading, the marks a session carries (outside the evidence, its evidence chip, the coach's call), what an edit counts as and a session's fuel |
| Today | `TodayResponse` (`GET /api/me/today`), `TodayAnswer`, `TodayWords` |
| State | `PlanStore` (`@Observable`, `@MainActor`) for the plan and the week, `TodayStore` (`@Observable`, `@MainActor`) for Today, `PlanLoadState` |
| A coach's draft | `PlanDrafting` (boundary), `PlanDraftClient` (live) and `PlanDraftEndpoints`: the subject-plan read of the coach's thread about an athlete, and its publish. `SubjectPlan` (the live plan, the draft, `DraftState`, the server's `proposed_dates`), `DraftChange` (each proposed date's sessions, by title), `PublishedDraft` and `CalendarPush`. `PlanDraftModel` (`@Observable`, `@MainActor`), the private lane's card: « Proposer à » publishes, « Plus tard » sets the proposal aside and writes nothing, keeping the draft; only a tap publishes. `PlanDraftWords` |

## Wiring it in the app

```swift
let plans = PlanClient(session: session, locale: clientLocale.uiLocale)
let store = PlanStore(reader: plans)
```

The view that shows the plan holds the store in `@State`, calls `load()` from `.task` and
`refresh()` from `.refreshable`, runs `followMidnight()` from `.task(id: store.timeZone)`, and
hands `follow(_:on:)` the notifications after which a held today can be stale (the app returning
to the foreground), from another `.task`; the store reads again at the athlete's midnight and
after each notification (`PlanStore`'s documentation has the snippet). A `refresh()` made while a
read is under way waits for that read. The Week view asks for another week with `show(week:)`;
every later read reads the week asked for, and weeks asked while a read is under way are passed
over for the last one, so paging quickly never shows a week passed on the way.
The stores have no reset: a new identity is a new shell (`SessionRootView`), and its stores go with the old one.

## Today

The strip and the sheet read `TodayStore`, not the plan store: it holds the last answer of
`GET /api/me/today`, which names the day to show (today, or from 18:00 on the athlete's clock,
tomorrow), its sessions, where they live, the day's timeline and the sync state. Each read sends the
answer's entity tag as `If-None-Match`, so a day that has not changed costs a `304` and no redraw.
`followDayChange()` reads again at 18:00 and at midnight in the answer's zone, and retries after a
minute, doubling up to an hour, when the answer still trails the clock; the app also reads again
when it returns to the foreground and when the network comes back.

## Whose today

The athlete's day is the server's: it computes `today` from the zone stored on the account, and
the calendar answer names that zone (`time_zone`, UTC for an account with none). The device's day
only chooses the first week the store asks for; when the answer's `today` falls in another week,
the store reads that week instead. A week asked for by its Monday (`show(week:)`) is read as
asked: only the week holding today follows the server's today.

`followMidnight()` waits, on the injected `PlanClock`, until the start of the day after the held
`today` in the answer's zone, then reads again; a phone in another zone than the account turns
the plan's day at the account's midnight, not its own. A workout's start time is formatted in the
same zone (`PlanSnapshot.timeZone`), so the hour shown always falls on the day the server filed
the workout under.

## Test bodies

`Tests/DravrPlanTests/Captures/` holds response bodies recorded from a local server with its
seeded demo accounts, the `planathlete.` ones from the athlete the `coach-plan-thread` seeder lays
one week for: three run sessions, no rest entry, no phase list. Every test that reads a plan week
decodes that capture. A key no capture holds (a rest entry, steps, fuelling, evidence, a second
session on one date) is decoded from an entry the test writes to the server's `DayCard`, and the
test says so.

The coach's subject-plan bodies (`Support/DraftFixture.swift`) are built in the shape
`SubjectPlanResponse` serializes to, around that capture: its plan is the live plan, and the
draft rewrites its Thursday and adds a Friday session. No seeded account holds such a draft on
demand; the live wire contract (`LiveTests/WireContractCoachTests.swift`) holds the scripted
coach's subject-plan bodies to a real server's.
