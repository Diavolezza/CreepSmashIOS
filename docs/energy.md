# Energy efficiency – measurements and changes

Running record of what was measured, what was changed and what it brought (material for a blog post and
the Green IT lectures at HFT Stuttgart). Tools: `tools/energy/` (Instruments Power Profiler and Time
Profiler on the device, release builds, the same scenes every time).

## Setup

- iPhone 17 Pro, iOS 27.2, release builds installed from Xcode.
- Scenes: start screen (60 s), start screen with music (60 s), game against 1 computer and against 3
  computers with the autopilot playing (90 s each). Sound effects on in all scenes.
- Two kinds of numbers:
  - **CPU share** of the app process (Instruments, phone on the cable). Precise, but only the app.
  - **Battery drain of the whole iPhone** in %/h (Power Profiler, phone on battery, connected to the Mac
    over Wi-Fi, auto-brightness off, brightness fixed at 49 %). Median from second 20 on (launch
    excluded). Battery 4,252 mAh ≈ 16 Wh, so 1 %/h ≈ 0.16 W.

## Round 1: start screen, button texts, audio, frame rate (version 1.0.6)

| Scene | CPU before | CPU after | Whole iPhone before | after | change |
|---|---:|---:|---:|---:|---:|
| Start screen | 10.1 % | 2.1 % | 5.94 %/h | 5.16 %/h | −13 % |
| Start screen with music | 10.9 % | 2.8 % | 6.56 %/h | 5.85 %/h | −11 % |
| Game vs. 1 computer | 29.3 % | 23.8 % | 5.73 %/h | 5.46 %/h | −5 % |
| Game vs. 3 computers | 30.6 % | 24.3 % | 5.83 %/h | 5.62 %/h | −4 % |

What brought something:

- **Start screen animation at 30 instead of 60 fps** (stars and grid move slowly), still while another
  page covers it and with Reduce Motion: CPU 10 → 2 %, GPU impact 0.33 → 0.03; the whole phone −11 to −13 %.
- **Button texts built once** – the largest find, only visible in the Time Profiler: the tooltips and
  accessibility labels of the 22 tower and creep buttons were localized anew with every change of the
  credits (20 times a second): about a quarter of the app's CPU time in a game. Now cached per language.

What brought nothing (measurable):

- **Limiting the boards to 60 fps**: iPhone apps run at 60 Hz anyway unless they ask for more
  (`CADisableMinimumFrameDurationOnPhone`). Kept (and 30 fps in Low Power Mode).
- **Game clock at 10 fps while paused**, **audio engine sleeping after 5 s of silence**: right in
  principle, no measurable effect in these scenes (no pauses; sound on).

Lessons:

- Measure before optimizing: the expected culprit (frame rate) was not one, the real one (text building)
  was invisible without a profiler.
- 20 % less CPU for the app is only ~4 % less power for the whole phone in a game: display, radio and
  the system's base load dominate. Judging an optimization by the app's own CPU number overstates it
  about five times.
- The black background of the retro look already saves display power on OLED.

Remaining: drawing the boards (~18 % of the app's CPU time) and SwiftUI's own work.

## Round 2: online games – baseline (version 1.0.11, protocol 7)

Each device sends a packet for every tick, 20 per second, also empty ones. Traffic measured in a real
Game Center game (two iPhones, 15 minutes): about 21 messages and 1.1 KB per second and direction,
about 1 MB per game.

Energy: `tools/energy/online.sh` – the iPhone plays against a simulator on the Mac over the local Wi-Fi
(Bonjour), both with the autopilot, map Rennbahn, 120 s from tick 0; for comparison the same game against
the computer (`-demo -demoFromStart`), right before it. Whole iPhone on battery, median from second 20.

| Scene | CPU | Whole iPhone | Networking impact |
|---|---:|---:|---:|
| Game vs. 1 computer (from tick 0) | 24.0 % | 5.10 %/h | 0.00 |
| Online game over Wi-Fi | 23.2 % | 5.76 %/h | 0.03 |

The online game costs about 13 % more for the whole phone (0.66 %/h ≈ 0.1 W), while the app's CPU share
is the same: the extra comes from the Wi-Fi radio, which can hardly sleep with 20 packets a second in each
direction. Single measurements; the radio's share shows in short spikes (up to 8 %/h).

## Round 3: bundles instead of a packet per tick (version 1.1, protocol 8)

Each device sends a bundle every few ticks: "my commands up to tick T", usually none, with the checksums
and a ping every 2 s inside. Short JSON keys, empty fields left out: an empty bundle is about 33 bytes.
Every device chooses its input delay from the measured round trip (bundle interval + the way to the others
+ 1 tick), at most 400 ms – beyond that the game rather waits now and then than reacting late to every tap.

Measured like round 2, with the network log on the iPhone, two bundle intervals (single measurements;
a first run was disturbed by a video playing on the phone and was repeated):

| | protocol 7 (every tick) | every 2 ticks | every 4 ticks |
|---|---:|---:|---:|
| Messages per second and direction | 21 | 10 | 5 |
| Wi-Fi bytes of the app in 2 minutes (received + sent, with TCP/IP) | 1,139 KB | 774 KB (−32 %) | 445 KB (−61 %) |
| Networking impact (Instruments) | 0.0066 | 0.0066 | 0.0029 |
| Whole iPhone, game vs. computer | 5.10 %/h | 5.32 %/h | 5.32 %/h |
| Whole iPhone, online game | 5.76 %/h | 5.78 %/h | 5.59 %/h |
| Extra for online | +0.66 %/h (+13 %) | +0.46 %/h (+9 %) | +0.27 %/h (+5 %) |
| Round trip iPhone ↔ simulator (median) | – | 222 ms | 241 ms |
| Time the game waited in 112 s | 0 (fixed delay 200 ms) | 1.0 s | 5.9 s |

Every 4 ticks saves the most – the iPhone's Wi-Fi sleeps between the packets – but packets *to* the phone
wait for its next wake-up, and the game stalled for a moment in more than half of all seconds. Every 2 ticks
still stalled now and then (1 s in two minutes). **Decision: a bundle every tick, as before** – the game must
not stall, not even rarely; game feel comes first. What protocol 8 keeps: the shorter messages, the
checksums inside the bundles instead of messages of their own, and the input delay from the measured round
trip (at most 400 ms).

Lesson for the blog: the energy of the radio and the reaction time are the same dial here. Fewer packets let
the Wi-Fi sleep – and that is exactly why packets to the phone arrive later. A measurable saving (a third of
the extra energy) was not worth a game that stalls.

The round trip includes the simulator on the Mac, which picks up its messages late when it is busy
(between two simulators on the same Mac: 250–600 ms). Between two iPhones it should be shorter; the real
test with people decides about the game feel.

## Round 4: the final protocol 8 (version 1.1, a bundle every tick)

Measured like rounds 2 and 3 (`NETLOG=1 bash tools/energy/online.sh final`): iPhone against the simulator over
the local Wi-Fi, both with the autopilot, Rennbahn, 120 s from tick 0, right after the same game against the
computer. Single measurement; the absolute values of the whole phone differ from round 2 (other day, other
battery level), so only the difference between the two scenes counts.

| | Game vs. computer | Online game |
|---|---:|---:|
| App CPU | 24.5 % | 25.3 % |
| Whole iPhone | 6.5 %/h | 6.7 %/h |
| Networking impact (Instruments) | 0.00 | 0.03 |

From the network log of the iPhone (online game, 122 s):

| | Protocol 7 (round 2) | Protocol 8, final |
|---|---:|---:|
| Messages per second, sent | 21 | 20 |
| Bytes per second, sent (app payload) | about 1,100 | 741 (−33 %) |
| Round trip iPhone ↔ simulator (median / max) | – | 29 / 74 ms |
| Input delay (median) | 4 ticks, fixed | 4 ticks = 200 ms, measured |
| Time the game waited | – | 0 s in 122 s |

The extra for online is now about +0.2 %/h (+3 %) instead of +0.66 %/h (+13 %) with protocol 7. With the
same number of messages, the shorter messages and the checksums inside the bundles let the Wi-Fi do less;
how much of the difference is that and how much is measurement noise, a single run cannot tell. The game
did not wait once. The round trip was much shorter than in round 3 (29 instead of about 220 ms): the
simulator on the Mac picked up its messages faster this time – the real games over Game Center (60–120 ms)
are the better reference.

In real games over Game Center (two and three players, Germany, 600 km apart): round trip 60–120 ms on
average, input delay mostly 4–5 ticks, at most 0.25 s of waiting per device in a 13-minute game, about
770 bytes per second and direction.

## Round 5: work nobody can see (after version 1.2.46)

Goal: a further saving without any loss of quality. Picture, sound, frame rate, reaction time and the online
display had to stay the same. A change that could not meet this was left out (see "Rejected ideas" below).

### Method

This round was measured on the Mac only (Apple M3 Max, Simulator with iOS 26.5, iPhone 17 Pro), with
`tools/energy/mac.sh`. The script builds two versions with optimized code and runs them alternately, 10 runs
each. A run plays four scenes of 30 s by itself, with a fixed seed, a fixed map and the autopilot:

- **duel**: game against 1 computer (Rennbahn)
- **four**: game against 3 computers (Wurmloch)
- **result**: result screen, from 2 s after the end of a game
- **tour**: start screen with the full-screen introduction open

The values come from the kernel (`proc_pid_rusage`) and cover the app process only. A test loop confirmed that
they are plausible in the Simulator: twice the work gave twice the instructions, the CPU time matched
`getrusage` and the clock rate was 3.5 to 4 GHz. The energy in joules is an estimate by the kernel. The script
also counts how often boards are drawn and views are evaluated. The counters are only compiled for this
measurement and are not in the app.

**Noise:** the same version measured against itself (5 runs each) differed in the median by at most 0.4 % in
instructions, 1.3 % in CPU time, 2.1 % in joules and 3.3 % in cycles. Instructions are therefore the most
reliable value.

Limits:

- Work in the Simulator is not battery use of a phone. Display, radio, GPU and the system are not included.
- Sound was off. The iPad, which shows more boards at a time, was not measured.
- A short trial showed CPU time and joules differing by a factor of two between runs. The likely reason is that
  macOS moves the app between fast and efficient cores. This did not happen in the long series.

### Changes

| Commit | Change |
|---|---|
| `942f142` | Measurement (the "before" version) |
| `68c49e5` | The boards were drawn up to 60 times a second behind the result. They now stop after the last effects. They go on while others still play online. |
| `191d3d7` | The game clock was part of the display values, so every view that showed any value was evaluated 20 times a second. Each value is now observed on its own. |
| `6dcaa27` | The background of the start screen pauses once the introduction covers it. With "Reduce Motion" the logo stands still. |

### Result

Median of 10 runs per version. ± is half the distance between the quartiles.

| Scene | Value | Before | ± | After | ± | Change |
|---|---|---:|---:|---:|---:|---:|
| duel | Instructions (billions) | 13.95 | 0.2 % | 11.21 | 0.4 % | −20 % |
| | CPU time (s) | 6.61 | 0.8 % | 6.27 | 1.3 % | −5 % |
| | Cycles (billions) | 14.25 | 1.1 % | 13.65 | 1.6 % | −4 % |
| | Energy estimate (J) | 2.59 | 2.1 % | 2.01 | 3.3 % | −22 % |
| four | Instructions (billions) | 14.06 | 0.1 % | 11.27 | 0.3 % | −20 % |
| | CPU time (s) | 6.67 | 0.9 % | 6.30 | 1.3 % | −6 % |
| | Cycles (billions) | 14.15 | 1.2 % | 13.77 | 1.9 % | −3 % |
| | Energy estimate (J) | 2.63 | 3.1 % | 2.04 | 1.8 % | −23 % |
| result | Instructions (billions) | 12.05 | 0.5 % | 0.21 | 1.6 % | −98 % |
| | CPU time (s) | 6.16 | 1.5 % | 0.26 | 1.1 % | −96 % |
| | Cycles (billions) | 13.56 | 2.5 % | 0.37 | 13.7 % | −97 % |
| | Energy estimate (J) | 1.84 | 2.5 % | 0.03 | 17.6 % | −98 % |
| tour | Instructions (billions) | 3.66 | 0.8 % | 1.01 | 0.1 % | −72 % |
| | CPU time (s) | 3.79 | 1.5 % | 1.10 | 1.7 % | −71 % |
| | Cycles (billions) | 5.73 | 4.6 % | 1.62 | 4.3 % | −72 % |
| | Energy estimate (J) | 0.41 | 5.9 % | 0.11 | 8.3 % | −72 % |

Counts in 30 s (600 ticks, median):

| | duel before | duel after | four before | four after |
|---|---:|---:|---:|---:|
| Board draws | 3,583 | 3,566 | 3,581 | 3,580 |
| Layout of the game screen | 600 | 0 | 600 | 11 |
| PlayerHeader | 1,200 | 28 | 600 | 28 |
| TowerColumn | 600 | 21 | 600 | 25 |
| CreepColumn | 600 | 21 | 600 | 25 |
| CreepTile | 9,600 | 28 | 9,600 | 24 |
| IncomeTimer | 600 | 600 | 600 | 600 |

On the result screen the board draws went from 3,597 to 0, under the introduction the background draws from 900
to 0. Raw values: `docs/energy/round5-old-new.csv` and `docs/energy/round5-noise.csv`.

Interpretation:

- The saving in a game is certain, but its size depends on the value: 20 % fewer instructions, only about 5 %
  less CPU time. Most of the remaining time goes into drawing the boards, which was not changed.
- The boards were drawn at about 60 fps before and after (median 59.7 and 59.4 in the duel, 59.7 and 59.7 with
  four players). Single runs dropped to between 51 and 55 fps, in the noise series also with the old version.
  Because the duel was slightly lower afterwards, the gaps between the frames were measured separately (6 runs
  each, 30 s): 1,790 frames before and 1,792 after, with about 10 and 9 skipped frames (median). There is no
  difference beyond the noise.
- The result and the introduction have the largest relative savings, but they are on the screen for a short
  time only. The introduction opens by itself once, on the first start.
- **Derived for the phone, not measured:** in round 1 a CPU share 19 % lower (29.3 to 23.8 %) went with 5 % less
  drain of the whole iPhone in the duel. At the same ratio, 5 % less CPU time gives about 1 % less drain during
  a game. If the phone saved as much as the instructions suggest, it would be about 5 %.
- Apple's own field data (App Store Connect, battery metrics) had no values for CreepSmash on 28 December 2026.

### Quality checks

- All core tests, app tests and UI tests passed on iPhone and iPad. No reference picture was changed.
- New tests let games go on under a visible screen and compare it pixel by pixel with a screen built anew.
  This covers a duel, four players until one is out, a selected tower with orders and the result while others
  play on.
- The boards at rest show the same picture as boards drawn anew. They wait for the last effect.
- One small difference to before: the edge of a board slowly turned blue behind the result, because a finished
  effect was drawn with a negative opacity. This drawing error is gone.

### Rejected ideas

These would save energy, but they could be noticed in the game:

| Idea | Reason against it |
|---|---|
| Draw quiet boards less often | Possible stutter when a board speeds up again, small boards less smooth |
| Renew the online status every 2 minutes instead of 30 s | Others would be shown as offline much later |
| Double game speed | A different game, with less time to react |
| Darker Canyon map | Looks different |
| Fewer network packets | The game stalls now and then (round 3) |
| Audio engine off at volume 0 | Sound may start late or stutter when it is turned up again |

Lesson: this waste cannot be seen on the screen. It shows when the number of drawn boards and evaluated views is
compared with the number of changes: 9,600 evaluations of the creep buttons in 30 s, where 28 were enough.
