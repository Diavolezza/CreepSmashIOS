# 1 Introduction and goals

> **arc42:** Describes the relevant requirements and the driving forces that software architects and the
> development team must consider. ([docs.arc42.org/section-1](https://docs.arc42.org/section-1/))

## 1.1 Requirements overview

CreepSmash is a multiplayer tower defense game for iPhone, iPad and Mac. Each player has a board of
16 × 16 cells with the same path on it. Creeps walk along the path. A creep that reaches the end costs the
owner of the board one life. Players spend credits in two ways:

- They build and upgrade towers on their own board. The towers shoot the creeps.
- They send creeps to the board of the next player. Every creep sent raises the sender's income for the
  rest of the game.

A player with no lives left is out. The last player still in the game wins.

The remake follows the rules and values of the Java original from 2008 (see [`docs/SPEC.md`](../SPEC.md)).
The main functions are:

| Function | Description |
|---|---|
| Game against the computer | One person against one to three computer opponents (easy, normal, hard) on one device |
| Online game | Two to four people over Game Center: invite friends, find random opponents or share a code. Free seats can be given to computers |
| Game nearby | Two to four people on the same Wi-Fi or peer-to-peer between nearby devices, without Game Center |
| Continue later | A game against the computer can be interrupted and continued, also after the app was closed |
| Records | Statistics, fastest wins and achievements on the device, mirrored to Game Center leaderboards and achievements |
| Evaluation after the game | Each player's defense rated in Green IT terms (defense rate, utilization, defense share) |
| Own maps (TestFlight only) | Map editor, test game, sharing maps as files |
| Two languages | English and German, switchable on the start screen |

## 1.2 Quality goals

The five most important quality goals, in order of priority:

| Priority | Quality goal | Motivation |
|---|---|---|
| 1 | Game feel (responsiveness) | The game must never stall, not even rarely. A tap on a tower or creep button takes effect within about 0.2 to 0.4 seconds, also in online games. When game feel and energy saving conflict, game feel has priority. |
| 2 | Fault tolerance against external input | Everything from other devices, Game Center, Bonjour or files is checked before use. Wrong data leads to a rejected message or a dropped connection, never to a crash. |
| 3 | Consistency of the game state | All devices of an online game compute exactly the same game. A divergence is detected within one second. |
| 4 | Energy efficiency | The app uses little battery, in menus and in games. An online game costs only a little more energy than a game against the computer. |
| 5 | Operability without operations | The game runs for years without a server, without operating costs and without anybody patching or restarting a service. |

Section 10 refines these goals into scenarios with measured values.

## 1.3 Stakeholders

| Role | Expectation |
|---|---|
| Players | A fast, fair game with friends or alone. No account of its own, no ads, no tracking. |
| Developer and maintainer (one person, Prof. Dr.-Ing. Gerhard Wanner) | Little effort for operations. Changes that can be tested on simulators. Clear rules for versions that play together. |
| Testers (friends and family with TestFlight builds) | A way to send a network log after a failed game. |
| Students of software architecture and Green IT at HFT Stuttgart | A complete, small example of arc42, of lockstep networking and of energy measurement on a mobile device. |
| Authors of the original (ten students, 2008) | Credit in the app. None of their code, graphics or sounds is used. |
| Apple (App Store review, Game Center) | Compliance with the App Store Review Guidelines and the privacy rules. |
