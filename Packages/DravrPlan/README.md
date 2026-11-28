# DravrPlan

The plan domain of the Dravr companion app: the athlete's two plan reads, their models, the days
they describe and the observable `PlanStore` the screens render from. It depends on `DravrAPI`
(requests, the session) and `DravrFoundation` (logging), and has no UI. Plan logic is the
server's: the package decodes what the server sends and never re-derives it.

| Area | Types |
|---|---|
| Reads | `PlanReading` (boundary), `PlanClient` (live, over `SessionManager`), `PlanEndpoints` |
| Answers | `TrainingPlanResponse` (`GET /api/me/training-plan`), `CalendarResponse` (`GET /api/me/calendar`) |
| The season | `PlanCard`, `GoalRace`, `PlanFlavour`, `PlanPhase`, `PlanWeek`, `PlanDate` |
| A day of the plan | `PlanDay`, `PlanStep`, `PlanFueling`, `FuelingWithheld`, `DayEvidence`, `TemplateValues`, `DayEdit`, `SessionAddress` |
| Open vocabularies | `PlanPhaseKind`, `RacePriority`, `EvidenceKind` and the other `RawRepresentable` structs: a value this build does not know keeps its spelling |
| Dates | `CivilDate`, `CalendarSpan`, `PlanClock` (boundary), `SystemPlanClock` (live) |
| What a day holds | `CalendarDay`, `PlanDayLookup`, `PlanSnapshot` |
| State | `PlanStore` (`@Observable`, `@MainActor`), `PlanLoadState` |

## Wiring it in the app

```swift
let plans = PlanClient(session: session, locale: clientLocale.uiLocale)
let store = PlanStore(reader: plans)
```

The view that shows the plan holds the store in `@State`, calls `load()` from `.task` and
`refresh()` from `.refreshable`, and calls `refresh()` again when the day changes and when the
scene becomes active (`PlanStore`'s documentation has the snippet). A `refresh()` made while a read
is under way waits for that read. `reset()` on sign-out forgets the plan.

## Whose today

The athlete's day is the server's: it computes `today` from the zone stored on the account. The
device's day only chooses the first week the store asks for; when the answer's `today` falls in
another week, the store reads that week instead.

## Test bodies

`Tests/DravrPlanTests/Captures/` holds response bodies recorded from a local server with its
seeded demo accounts, the `planathlete.` ones from the athlete the `coach-plan-thread` seeder lays
one week for: three run sessions, no rest entry, no phase list. Every test that reads a plan week
decodes that capture. A key no capture holds (a rest entry, steps, fuelling, evidence, a second
session on one date) is decoded from an entry the test writes to the server's `DayCard`, and the
test says so.
