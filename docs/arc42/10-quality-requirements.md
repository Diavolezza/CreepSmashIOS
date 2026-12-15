# 10 Quality requirements

> **arc42:** Contains all quality requirements as a quality tree with scenarios. The most important ones
> have already been described in section 1.2 (quality goals).
> ([docs.arc42.org/section-10](https://docs.arc42.org/section-10/))

## 10.1 Quality requirements overview

The tree refines the quality goals from section 1.2. The categories follow ISO/IEC 25010. Each leaf
points to a scenario in section 10.2.

```mermaid
flowchart LR
    q((Quality))

    q --> perf[Performance efficiency]
    perf --> p1[Q1 Reaction to a tap]
    perf --> p2[Q2 No stalls in online games]
    perf --> p3[Q3 Energy of a game]
    perf --> p4[Q4 Energy of an online game]
    perf --> p5[Q5 Energy of the start screen]

    q --> rel[Reliability]
    rel --> r1[Q6 Broken message]
    rel --> r2[Q7 Divergent devices]
    rel --> r3[Q8 Host leaves]
    rel --> r4[Q9 Opponent loses network]

    q --> comp[Compatibility]
    comp --> c1[Q10 Different app versions]

    q --> maint[Maintainability]
    maint --> m1[Q11 Change a rule value]
    maint --> m2[Q12 Test network play without devices]

    q --> port[Portability]
    port --> o1[Q13 Same app on iPhone, iPad, Mac]

    q --> sec[Security and privacy]
    sec --> s1[Q14 No data collection]
    sec --> s2[Q15 Cheating by sending commands]

    q --> ops[Operability]
    ops --> op1[Q16 Years without maintenance]
```

## 10.2 Quality scenarios

Each scenario has a stimulus, the environment and the expected response with a measure. Where a value was
measured, the last column gives it with its source. The target values in the response column were set when
this documentation was written, based on the measurements. They are not requirements from an earlier
specification.

| ID | Stimulus and environment | Response and measure | Measured |
|---|---|---|---|
| Q1 | A player taps "send creep" in an online game over Game Center. | The creep appears on all devices after the input delay, at most 8 ticks (0.4 s). | Input delay 4 to 5 ticks (0.2 to 0.25 s) in real games ([energy.md](../energy.md), round 4) |
| Q2 | A 13-minute online game with two or three people over Game Center, Wi-Fi, devices in different towns. | Each device waits less than 1 s in total for packets of others. | At most 0.25 s per device |
| Q3 | A game against one computer for 90 s on an iPhone 17 Pro. | The app uses less than 25 % CPU. | 23.8 % after round 1 ([energy.md](../energy.md)) |
| Q4 | The same game online against another device over Wi-Fi, 120 s. | The whole iPhone uses at most 10 % more battery than in the game against the computer. | About +3 % (single measurement, round 4) |
| Q5 | The start screen is open for 60 s. | The app uses less than 3 % CPU. | 2.1 % (round 1) |
| Q6 | A device receives a message that cannot be decoded, a TCP message larger than 1 MB, or a setup with implausible values. | The message is ignored or the connection is dropped. The app does not crash. | `RobustnessTests` |
| Q7 | Two devices compute different states (a bug). | The difference is detected within 20 ticks (1 s). The game stops on all devices with a message. | `NetworkTests` |
| Q8 | The host leaves a game of three people. | The other two continue from the same state after a countdown, within 15 s. | `NetworkTests`, `./build.sh quad hostquit` |
| Q9 | The last opponent switches off the network in a Game Center round. | The device that stayed online wins. The device without network gets no win. | `ConnectionCheck`, since version 1.0.9 |
| Q10 | A device with app 1.1 searches for a game while a device with 1.2 also searches. | The devices never connect. In a game nearby the app tells the player which device needs an update. | Bonjour service name and `playerGroup` |
| Q11 | The developer changes the income interval. | One value in `Rules.swift` changes. The developer raises the simulation and protocol versions and records the change in `docs/SPEC.md`. | Done for 15 s → 10 s → 8 s |
| Q12 | The developer changes the lockstep protocol. | `swift test` checks games of two to four devices with in-memory transports, including handover, within seconds. `./build.sh quad` lets four simulators play. | 187 core tests |
| Q13 | The app is released. | The same build runs on iPhone, iPad and Mac without separate code. | One target, "Designed for iPad" on the Mac |
| Q14 | Apple reviews the privacy label. | No data is collected, no tracking. | App Store entry "Data Not Collected" |
| Q15 | A modified app sends a command to build a tower without enough credits. | Every device rejects the command in the same tick. The game state stays the same on all devices. | `Game.execute` checks |
| Q16 | No developer works on the app for a year. | Online games still work. There is no server that could expire. | Depends only on Game Center (section 11) |
