# 2 Constraints

> **arc42:** Anything that constrains teams in design and implementation decisions or decisions about
> related processes. ([docs.arc42.org/section-2](https://docs.arc42.org/section-2/))

## 2.1 Technical constraints

| Constraint | Background |
|---|---|
| iOS and iPadOS 17 or later; Mac as "Designed for iPad" app | The Mac runs the iPad app unchanged on Apple silicon. There is no separate macOS target. |
| Swift and SwiftUI, Xcode 16 or later | Native code for the lowest energy use and full access to GameKit and the Network framework. |
| Game Center for online play | Game Center exists only on Apple devices. It does not run in the simulator, so every online test needs two real devices with two Apple accounts. |
| Party codes need iOS 26 | Game Center activities with a party code (`GKGameActivity`) exist only from iOS 26 on. Older devices can invite and find random opponents. |
| Local network permission | Games nearby use Bonjour. iOS asks the player once for permission to use the local network. |
| Tick of 50 ms | The original computes 20 ticks per second. The remake keeps this, because all speeds and reload times in the rules are given in ticks. |

## 2.2 Organizational constraints

| Constraint | Background |
|---|---|
| One developer, working with an AI assistant | All code was written with Claude. Every rule must be visible in the code, in the tests or in `docs/`. |
| No server of its own | The servers of the original from 2008 needed patches and restarts. The students who built them were gone after the semester. The remake must run without any service that someone has to maintain. |
| Free app, no ads, no tracking | The App Store lists CreepSmash as an app without data collection. |
| Few App Store releases | Each release goes through Apple's review. Releases are bundled. Test builds go to TestFlight. |
| Tests on the developer's Mac | `./build.sh` runs the core tests and builds the app. `./build.sh duo` and `./build.sh quad` let two to four simulators play each other over the local network. |

## 2.3 Conventions and legal constraints

| Constraint | Background |
|---|---|
| MIT License for the remake | The original is under the GPLv3, which is considered incompatible with the App Store. The authors of the original could not be reached. Therefore every graphic, sound, piece of music and map is new. The tests only use the path points of the original map "Blue" to check the rules. |
| Fonts under the SIL Open Font License | Press Start 2P, VT323 and Orbitron; the license files lie next to the fonts. |
| English in the repository | Code, comments, commit messages and documentation are in English. The app itself is in English and German. |
| Version scheme 1.M.P (build B) | M changes with every change that breaks network play, P counts the commits within M (see section 8.6). |
