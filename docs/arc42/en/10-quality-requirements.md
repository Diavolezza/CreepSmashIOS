# 10 Quality requirements

## 10.1 Quality requirements overview

Refines the quality goals of section 1.2. Characteristics from ISO/IEC 25010, scenarios in 10.2.

| Characteristic | Quality goal (section 1.2) | Requirement | Scenarios |
|---|---|---|---|
| Performance efficiency | 1 Game feel | Taps take effect quickly, online games do not stall. | Q1, Q2 |
| Performance efficiency | 4 Energy efficiency | Little CPU and battery in menus, in games and online. | Q3, Q4, Q5, Q17 |
| Reliability | 2 Fault tolerance | Broken or hostile input does not crash the app. | Q6, Q15 |
| Reliability | 3 Consistency | Divergent devices are detected. | Q7 |
| Reliability | 1 Game feel | A round survives the loss of the host. | Q8 |
| Reliability | 2 Fault tolerance | A lost connection has a fair outcome. | Q9 |
| Compatibility | 3 Consistency | Different app versions never play together. | Q10 |
| Maintainability | none | Rule values and the protocol can be changed safely. | Q11, Q12 |
| Portability | none | One build for iPhone, iPad and Mac. | Q13 |
| Security and privacy | 5 Operability without operations | No personal data, no backend of its own. | Q14 |
| Security and privacy | 3 Consistency | Commands from a modified app have no effect. | Q15 |
| Operability | 5 Operability without operations | Online games work for years without a developer. | Q16 |

## 10.2 Quality scenarios

Type: usage (normal operation), change (of system or environment), failure. Target: the measure the response
must meet. Evidence: measured value with source, test or mechanism in the code. Targets Q1 to Q5 derived
from [`docs/energy.md`](../../energy.md).

| ID | Type | Stimulus and environment | Expected response | Target | Evidence |
|---|---|---|---|---|---|
| Q1 | usage | Tap "send creep" in an online game over Game Center | Creep appears on all devices after the input delay | ≤ 0.4 s (8 ticks) | 0.2 to 0.25 s (4 to 5 ticks) in real games, energy.md round 4 |
| Q2 | usage | 13-minute online game, two or three people, Game Center, Wi-Fi, different towns | No noticeable stalls | < 1 s waiting per device and game | ≤ 0.25 s per device |
| Q3 | usage | Game against one computer, 90 s, iPhone 17 Pro | Most of the CPU stays unused | ≤ 25 % CPU | 23.8 %, energy.md round 1 |
| Q4 | usage | Same game online against another device, Wi-Fi, 120 s | Only a little more battery than against the computer | ≤ 10 % more battery, whole iPhone | about 3 % (single measurement), energy.md round 4 |
| Q5 | usage | Start screen open for 60 s | Hardly any CPU | ≤ 3 % CPU | 2.1 %, energy.md round 1 |
| Q6 | failure | Undecodable message, TCP message > 1 MB, implausible setup | Message ignored or connection dropped | no crash | `RobustnessTests` |
| Q7 | failure | Two devices compute different states (bug) | Game stops on all devices with a message | detected within 1 s (20 ticks) | `NetworkTests` |
| Q8 | failure | Host leaves a game of three | The other two continue from the same state after a countdown | within 15 s | `NetworkTests`, `MatchStateTests`, `./build.sh quad hostquit` |
| Q9 | failure | Last opponent switches off the network in a Game Center round | The device that stayed online wins | device without network never wins | `ConnectionCheck`, since 1.0.9 |
| Q10 | change | App 1.1 and app 1.2 search at the same time | No connection. Nearby the app says which side is newer. | no connection across protocol versions | Bonjour service name, `playerGroup` |
| Q11 | change | Developer changes the income interval | One value in `Rules.swift`. Simulation and protocol versions raised, `docs/SPEC.md` updated. | one code file changed | done for 15 s, 10 s, 8 s |
| Q12 | change | Developer changes the lockstep protocol | Automated tests play two to four devices, including a handover | seconds on the Mac, no device | 226 package tests incl. reference games and message format, `./build.sh quad` |
| Q13 | usage | Release | Same build on iPhone, iPad and Mac | no Mac-specific code paths | one target, "Designed for iPad" on the Mac |
| Q14 | usage | Apple reviews the privacy label | Only the anonymous entry of the online count (8.11), no tracking | "Data Not Linked to You": product interaction | App Store entry |
| Q15 | failure | Modified app sends "build tower" without enough credits | Every device rejects it in the same tick | same state on all devices | checks in `Game.execute` |
| Q16 | change | Nobody works on the app for a year | Online games still work | no server that could expire | depends only on Game Center, CloudKit only for the online count (section 11) |
| Q17 | usage | Result screen open after a game against one computer, 30 s, Simulator on the Mac | Boards no longer drawn | ≤ 5 % of the work during a game | 2 % (0.21 billion instructions, a game 11.21), energy.md round 5 |
