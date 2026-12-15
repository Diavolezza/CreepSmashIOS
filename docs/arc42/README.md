# CreepSmash architecture documentation (arc42)

This folder describes the architecture of CreepSmash for iOS, iPadOS and macOS. It follows the
[arc42 template](https://docs.arc42.org/home/) section by section. Each section is one Markdown file.

CreepSmash is a remake of a multiplayer tower defense game that ten students wrote in Java in 2008 in the
course *Informatikprojekt 2* at HFT Stuttgart. The remake is written in Swift, is free in the App Store and
plays online with two to four people without a server of its own.

## Sections

| No. | Section | Content in short |
|---|---|---|
| 1 | [Introduction and goals](01-introduction-and-goals.md) | What the app does, the five most important quality goals, stakeholders |
| 2 | [Constraints](02-constraints.md) | Apple platforms, a single developer, no server, licenses |
| 3 | [Context and scope](03-context-and-scope.md) | Players, Game Center, App Store, other devices nearby |
| 4 | [Solution strategy](04-solution-strategy.md) | Deterministic core, lockstep, a host device instead of a server |
| 5 | [Building block view](05-building-block-view.md) | Swift package `CreepSmashCore` and the app around it |
| 6 | [Runtime view](06-runtime-view.md) | Game loop, online game, host handover, continuing a saved game |
| 7 | [Deployment view](07-deployment-view.md) | Devices, App Store, TestFlight, GitHub Pages |
| 8 | [Crosscutting concepts](08-crosscutting-concepts.md) | Determinism, checking external input, energy, localization, versions |
| 9 | [Architecture decisions](09-architecture-decisions.md) | Ten short ADRs |
| 10 | [Quality requirements](10-quality-requirements.md) | Quality tree and scenarios with measured values |
| 11 | [Risks and technical debt](11-risks-and-technical-debt.md) | Known limits and open items |
| 12 | [Glossary](12-glossary.md) | Terms from the game and from the code |

## Sources

The content comes from the code in this repository, from [`docs/SPEC.md`](../SPEC.md) (rules and
values), from [`docs/energy.md`](../energy.md) (energy measurements) and from the network logs of test
games in November 2026. Single measurements are marked as such.

## Diagrams

All diagrams are [Mermaid](https://mermaid.js.org/) blocks inside the Markdown files. GitHub draws them
directly. To change a diagram, edit the text in the `mermaid` block. The
[Mermaid Live Editor](https://mermaid.live/) shows the result while typing. Most diagrams are flowcharts
(`flowchart`) and sequence diagrams (`sequenceDiagram`), so no extra tool is needed.

## Notes for readers who learn arc42

- A short box at the start of each section gives its purpose according to arc42, with a link to the
  arc42 page. The rest of the section is the content for CreepSmash.
- arc42 allows leaving sections short. Section 7 is short here because an app has little infrastructure.
  Sections 4, 8 and 9 are long because most design work went into the network play without a server.
- Decisions appear in two places. Section 4 names them in one line each. Section 9 explains each one as an
  ADR with context, alternatives and consequences.
- Quality goals in section 1 are the top three to five. Section 10 refines them into a tree and into
  scenarios that can be checked.
