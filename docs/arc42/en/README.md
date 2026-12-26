# CreepSmash architecture documentation (arc42)

Architecture of CreepSmash for iOS, iPadOS and macOS, following the
[arc42 template](https://docs.arc42.org/home/). One Markdown file per section.

CreepSmash remakes a multiplayer tower defense game that ten students wrote in Java in 2008 (course
*Informatikprojekt 2*, HFT Stuttgart). The remake is in Swift, free in the App Store and plays online
with two to four people without a server of its own.

## Architecture at a glance

[![Architecture of CreepSmash: app, game core CreepSmashCore and Apple's services](../images/architecture.en.svg)](https://diavolezza.github.io/creepsmash/architecture.html)

On the [interactive page](https://diavolezza.github.io/creepsmash/architecture.html) you can click the building blocks. It has explanations and links
to the code.

The green arrows show the course of a game. In the picture the lobby belongs to the `Matchmaker`, its code is in
`CreepSmashCore`. Sound, music, the online check and `tools/` are not in the picture. Section 5 has the details.

## Sections

| No. | Section | Content in short |
|---|---|---|
| 1 | [Introduction and goals](01-introduction-and-goals.md) | What the app does, the five most important quality goals, stakeholders |
| 2 | [Constraints](02-constraints.md) | Apple platforms, a single developer, no server, licenses |
| 3 | [Context and scope](03-context-and-scope.md) | Players, Game Center, CloudKit, App Store, other devices nearby |
| 4 | [Solution strategy](04-solution-strategy.md) | Deterministic core, lockstep, a host device instead of a server |
| 5 | [Building block view](05-building-block-view.md) | Swift package `CreepSmashCore` and the app around it |
| 6 | [Runtime view](06-runtime-view.md) | Game loop, online game, host handover, continuing a saved game |
| 7 | [Deployment view](07-deployment-view.md) | Devices, App Store, TestFlight, GitHub Pages |
| 8 | [Crosscutting concepts](08-crosscutting-concepts.md) | Determinism, input checks, energy, versions, services, layers and patterns |
| 9 | [Architecture decisions](09-architecture-decisions.md) | Eleven short ADRs |
| 10 | [Quality requirements](10-quality-requirements.md) | Quality tree and scenarios with measured values |
| 11 | [Risks and technical debt](11-risks-and-technical-debt.md) | Known limits and open items |
| 12 | [Glossary](12-glossary.md) | Terms from the game and from the code |

## Sources

Code in this repository, [`docs/SPEC.md`](../../SPEC.md) (rules and values),
[`docs/energy.md`](../../energy.md) (energy measurements), network logs of test games in November 2026.
Single measurements are marked as such.

## Diagrams

All diagrams in the sections are [Mermaid](https://mermaid.js.org/) blocks, drawn directly by GitHub. To change one, edit
the text in the `mermaid` block. The [Mermaid Live Editor](https://mermaid.live/) shows the result while
typing. No extra tool needed.

The overview picture above is generated with [Archify](https://github.com/tt-a1i/archify) from
[`architecture.en.json`](../images/architecture.en.json). **After larger changes to the app it must be
generated again** if building blocks or connections in it no longer match the app. The steps are in
[`images/README.md`](../images/README.md).
