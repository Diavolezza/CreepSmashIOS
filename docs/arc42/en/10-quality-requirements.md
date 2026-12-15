# 10 Quality requirements

## 10.1 Quality requirements overview

The table refines the quality goals from section 1.2. The characteristics are those of ISO/IEC 25010. The
scenarios are in section 10.2.

| Characteristic | Quality goal (section 1.2) | Requirement | Scenarios |
|---|---|---|---|
| Performance efficiency | 1 Game feel | Taps take effect quickly, online games do not stall. | Q1, Q2 |
| Performance efficiency | 4 Energy efficiency | Little CPU and battery in menus, in games and online. | Q3, Q4, Q5 |
| Reliability | 2 Fault tolerance | Broken or hostile input does not crash the app. | Q6, Q15 |
| Reliability | 3 Consistency | Divergent devices are detected. | Q7 |
| Reliability | 1 Game feel | A round survives the loss of the host. | Q8 |
| Reliability | 2 Fault tolerance | A lost connection has a fair outcome. | Q9 |
| Compatibility | 3 Consistency | Different app versions never play together. | Q10 |
| Maintainability | none | Rule values and the protocol can be changed safely. | Q11, Q12 |
| Portability | none | One build for iPhone, iPad and Mac. | Q13 |
| Security and privacy | 5 Operability without operations | No data collection, no backend. | Q14 |
| Security and privacy | 3 Consistency | Commands from a modified app have no effect. | Q15 |
| Operability | 5 Operability without operations | Online games work for years without a developer. | Q16 |

## 10.2 Quality scenarios

Each scenario describes a stimulus in a given environment and the expected response. The type is usage
(normal operation), change (of the system or its environment) or failure. The target is the
measure the response must meet. The evidence column shows how the scenario was checked: a measured value
with its source, a test or a mechanism in the code. The targets for performance and energy (Q1 to Q5) were
derived from the measurements in [`docs/energy.md`](../../energy.md).

| ID | Type | Stimulus and environment | Expected response | Target | Evidence |
|---|---|---|---|---|---|
| Q1 | usage | A player taps "send creep" in an online game over Game Center. | The creep appears on all devices after the input delay. | at most 0.4 s (8 ticks) | 0.2 to 0.25 s (4 to 5 ticks) in real games, energy.md round 4 |
| Q2 | usage | A 13-minute online game with two or three people over Game Center, Wi-Fi, devices in different towns. | The game runs without noticeable stalls. | less than 1 s of waiting per device and game | at most 0.25 s per device |
| Q3 | usage | A game against one computer for 90 s on an iPhone 17 Pro. | The app leaves most of the CPU unused. | at most 25 % CPU | 23.8 %, energy.md round 1 |
| Q4 | usage | The same game online against another device over Wi-Fi, 120 s. | An online game costs only a little more battery than a game against the computer. | at most 10 % more battery for the whole iPhone | about 3 % more (single measurement), energy.md round 4 |
| Q5 | usage | The start screen is open for 60 s. | The menu uses hardly any CPU. | at most 3 % CPU | 2.1 %, energy.md round 1 |
| Q6 | failure | A device receives a message that cannot be decoded, a TCP message larger than 1 MB, or a setup with implausible values. | The message is ignored or the connection is dropped. | no crash | `RobustnessTests` |
| Q7 | failure | Two devices compute different states (a bug). | The game stops on all devices with a message. | detected within 1 s (20 ticks) | `NetworkTests` |
| Q8 | failure | The host leaves a game of three people. | The other two continue from the same state after a countdown. | within 15 s | `NetworkTests`, `./build.sh quad hostquit` |
| Q9 | failure | The last opponent switches off the network in a Game Center round. | The device that stayed online wins. | the device without network never wins | `ConnectionCheck`, since version 1.0.9 |
| Q10 | change | A device with app 1.1 searches for a game while a device with 1.2 also searches. | The devices do not connect. In a game nearby the app tells the player which device needs an update. | no connection between different protocol versions | Bonjour service name and `playerGroup` |
| Q11 | change | The developer changes the income interval. | One value in `Rules.swift` changes. The developer raises the simulation and protocol versions and records the change in `docs/SPEC.md`. | one file of code changed | done for 15 s, 10 s and 8 s |
| Q12 | change | The developer changes the lockstep protocol. | Automated tests check games of two to four devices, including a host handover. | runs in seconds on the Mac, no device needed | 213 core package tests incl. reference games and message format, `./build.sh quad` |
| Q13 | usage | The app is released. | The same build runs on iPhone, iPad and Mac. | no platform-specific code paths for the Mac | one target, "Designed for iPad" on the Mac |
| Q14 | usage | Apple reviews the privacy label. | No data is collected, no tracking. | label "Data Not Collected" | App Store entry |
| Q15 | failure | A modified app sends a command to build a tower without enough credits. | Every device rejects the command in the same tick. | game state equal on all devices | checks in `Game.execute` |
| Q16 | change | No developer works on the app for a year. | Online games still work. | no server that could expire | depends only on Game Center (section 11) |
