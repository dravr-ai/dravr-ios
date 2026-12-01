# Product

<!-- impeccable:product-schema 1 -->

## Platform

ios

## Users

Primary: athletes, self-coached or in a group a human coach runs, who talk to their Dravr agent
between sessions: they read what today holds, follow their plan and answer check-ins.

Secondary: human coaches, in their group rooms and in threads about one athlete.

## Product Purpose

The native companion to Dravr (app.dravr.ai) for iPhone, Apple Watch and widgets: the athlete's
conversation with their agent, with Today, the plan and check-ins reachable from it. It is a
client of the Dravr server, which holds the athlete's data and runs the agent.

## Positioning

Not recorded in this repository, which is public. The current positioning lives in the team's
private knowledge base (dravr-vault): `Market Research/32-Gap-Analysis-and-Differentiators-2026-11.md`,
§7 "Sharpened differentiators", and the newer entries indexed in `Market Research/README.md`. Read
it there before positioning or copy work, and do not restate it here.

## Operating Context

- The thread is the shell's root: a person in one thread lands in it, a person in several lands on
  the list of threads. Profile and settings open from the avatar; Today opens from the strip above
  the composer and from the plan button (README, "The app's spine").
- The AI is the athlete's agent, never a coach. "Coach" always means the human coach.
- Debug builds talk to a local Pierre server; Release builds talk to app.dravr.ai.

## Capabilities and Constraints

- iOS 26 and watchOS 26 deployment targets, Swift 6 with complete strict concurrency, and
  `project.yml` (XcodeGen) as the source of truth (AGENTS.md, "Facts already decided").
- There is no DESIGN.md. The design authority is AGENTS.md ("Design: Liquid Glass and system
  materials", "Strings, colours, assets") and the generated Boreal tokens and strings
  (`DravrDesign` from `design/tokens`, `DravrStrings` from `design/strings`), vendored from the
  platform and pinned by lockfiles. Glass belongs to the navigation and control layer, never to
  content; icons are SF Symbols; text uses text styles.
- Every user-facing string is in a String Catalog in five languages: en (the development
  language), fr, es, de and pt.
- Distribution is blocked on the App Store Connect key (carnet#1647); there is no TestFlight lane.

## Accessibility & Inclusion

- Every control has an accessibility label and the right traits; decorative images are hidden.
  Headings carry `.isHeader`. The minimum hit target is 44 × 44 pt.
- Layouts hold at the largest accessibility text sizes, and Reduce Transparency and Increase
  Contrast fall back through the system glass implementations.
