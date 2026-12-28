# 1 Introduction and goals

## 1.1 Requirements overview

CreepSmash is a multiplayer tower defense game for iPhone, iPad and Mac. Each player has a board of
16 × 16 cells with the same path. Creeps walk along it. A creep reaching the end costs the board's owner a
life. Credits go into:

- towers on the own board, which shoot creeps
- creeps sent to the next player, which raise the sender's income for good

No lives left: out. The last player in the game wins. If the last players go out in the same tick, it is
a draw. Rules and values follow the 2008 Java original
([`docs/SPEC.md`](../../SPEC.md)).

Goals: the game of 2008 playable again, free and without ads. Online play that runs without anybody
operating it. An example for teaching software architecture and Green IT.

Main functions:

| Function | Description |
|---|---|
| Game against the computer | One person against one to three computer opponents (easy, normal, hard) on one device |
| Online game | Two to four people over Game Center: invite friends, random opponents (search ends after 30 s) or a code. Free seats can go to computers. |
| Game nearby | Two to four people on the same Wi-Fi or peer-to-peer, without Game Center |
| Continue later | Interrupt a game against the computer and continue it, also after closing the app |
| Records | Statistics, fastest wins, achievements on the device, mirrored to Game Center |
| Evaluation after the game | Each player's defense rated in Green IT terms (defense rate, utilization, defense share) |
| Own maps | Editor, test game, sharing as file, playing in rounds with code or invitation |
| Two languages | English and German, switchable on the start screen |

## 1.2 Quality goals

Top five, by priority:

| Priority | Quality goal | Motivation | Scenarios |
|---|---|---|---|
| 1 | Game feel (responsiveness) | Never stall, not even rarely. A tap takes effect within about 0.2 to 0.4 s, also online. Game feel beats energy saving. | Q1, Q2, Q8 |
| 2 | Fault tolerance against external input | Everything from other devices, Game Center, Bonjour or files is checked before use. Wrong data: rejected message or dropped connection, never a crash. | Q6, Q9, Q15 |
| 3 | Consistency of the game state | All devices compute exactly the same game. A divergence is detected within 1 s. | Q7, Q10, Q15 |
| 4 | Energy efficiency | Little battery in menus and games. Online costs only a little more than against the computer. | Q3, Q4, Q5, Q17 |
| 5 | Operability without operations | Runs for years without server, operating costs or anybody patching a service. | Q14, Q16 |

Section 10 refines them into scenarios with measured values.

## 1.3 Stakeholders

| Role | Expectation |
|---|---|
| Players | A fast, fair game with friends or alone. No own account, no ads, no tracking. |
| Developer and maintainer (one person, Prof. Dr.-Ing. Gerhard Wanner) | Little operations effort. Changes testable on simulators. Clear rules which versions play together. |
| Testers (friends and family with TestFlight builds) | A way to send a network log after a failed game. |
| Lecturers and students at HFT Stuttgart (software architecture, Green IT) | Example of network play without a server and of energy measurement on a mobile device: code, measurements and decisions in one place. |
| Authors of the original (ten students, 2008) | Credit in the app. None of their code, graphics or sounds is used. |
| Apple (App Store review, Game Center) | Compliance with App Store Review Guidelines and privacy rules. |
