# 10 Quality requirements

## 10.1 Quality requirements overview

The tree refines the quality goals from section 1.2. The categories are those of ISO/IEC 25010. Each leaf is a scenario in
section 10.2.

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

Each scenario describes a stimulus in a given environment and the expected response. The target is the
measure the response must meet. The evidence column shows how the scenario was checked: a measured value
with its source, a test or a mechanism in the code. The targets for performance and energy (Q1 to Q5) were
derived from the measurements in [`docs/energy.md`](../../energy.md).

| ID | Stimulus and environment | Expected response | Target | Evidence |
|---|---|---|---|---|
| Q1 | A player taps "send creep" in an online game over Game Center. | The creep appears on all devices after the input delay. | at most 0.4 s (8 ticks) | 0.2 to 0.25 s (4 to 5 ticks) in real games, energy.md round 4 |
| Q2 | A 13-minute online game with two or three people over Game Center, Wi-Fi, devices in different towns. | The game runs without noticeable stalls. | less than 1 s of waiting per device and game | at most 0.25 s per device |
| Q3 | A game against one computer for 90 s on an iPhone 17 Pro. | The app leaves most of the CPU unused. | at most 25 % CPU | 23.8 %, energy.md round 1 |
| Q4 | The same game online against another device over Wi-Fi, 120 s. | An online game costs only a little more battery than a game against the computer. | at most 10 % more battery for the whole iPhone | about 3 % more (single measurement), energy.md round 4 |
| Q5 | The start screen is open for 60 s. | The menu uses hardly any CPU. | at most 3 % CPU | 2.1 %, energy.md round 1 |
| Q6 | A device receives a message that cannot be decoded, a TCP message larger than 1 MB, or a setup with implausible values. | The message is ignored or the connection is dropped. | no crash | `RobustnessTests` |
| Q7 | Two devices compute different states (a bug). | The game stops on all devices with a message. | detected within 1 s (20 ticks) | `NetworkTests` |
| Q8 | The host leaves a game of three people. | The other two continue from the same state after a countdown. | within 15 s | `NetworkTests`, `./build.sh quad hostquit` |
| Q9 | The last opponent switches off the network in a Game Center round. | The device that stayed online wins. | the device without network never wins | `ConnectionCheck`, since version 1.0.9 |
| Q10 | A device with app 1.1 searches for a game while a device with 1.2 also searches. | The devices do not connect. In a game nearby the app tells the player which device needs an update. | no connection between different protocol versions | Bonjour service name and `playerGroup` |
| Q11 | The developer changes the income interval. | One value in `Rules.swift` changes. The developer raises the simulation and protocol versions and records the change in `docs/SPEC.md`. | one file of code changed | done for 15 s, 10 s and 8 s |
| Q12 | The developer changes the lockstep protocol. | Automated tests check games of two to four devices, including a host handover. | runs in seconds on the Mac, no device needed | 187 core tests (`swift test`), `./build.sh quad` |
| Q13 | The app is released. | The same build runs on iPhone, iPad and Mac. | no platform-specific code paths for the Mac | one target, "Designed for iPad" on the Mac |
| Q14 | Apple reviews the privacy label. | No data is collected, no tracking. | label "Data Not Collected" | App Store entry |
| Q15 | A modified app sends a command to build a tower without enough credits. | Every device rejects the command in the same tick. | game state equal on all devices | checks in `Game.execute` |
| Q16 | No developer works on the app for a year. | Online games still work. | no server that could expire | depends only on Game Center (section 11) |
