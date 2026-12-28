import SwiftUI

/// Countdown to the next income payment (for both players at the same time): a ring that runs down,
/// the seconds in the middle. The last three seconds light up.
struct IncomeTimer: View {
    let seconds: Int
    /// Remaining share of the interval, 1 = just paid, 0 = payment now.
    let fraction: Double
    /// False when the game is over or paused: the clock stands still and does not blink.
    var running = true

    var body: some View {
        #if ENERGY
        let _ = EnergyCounters.count(.incomeTimer)
        #endif
        let soon = running && seconds <= 3
        // The last three seconds blink: gold disc with a dark number, alternating four times a second.
        TimelineView(.animation(minimumInterval: 0.05, paused: !soon)) { timeline in
            let on = !soon || Int(RenderClock.date(timeline.date).timeIntervalSinceReferenceDate * 4) % 2 == 0
            ZStack {
                Circle().fill(soon && on ? Theme.gold : Color.black)
                Circle().stroke(Color.gray.opacity(0.4), lineWidth: Theme.s(4))
                Circle()
                    .trim(from: 0, to: max(0, min(1, fraction)))
                    .stroke(soon ? Theme.warning : Theme.gold, style: StrokeStyle(lineWidth: Theme.s(4), lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(seconds)")
                    .font(Theme.pixel(13))
                    .foregroundStyle(soon ? (on ? Color.black : Theme.gold) : Theme.gold)
            }
            .shadow(color: Theme.gold.opacity(soon && on ? 0.9 : 0), radius: Theme.s(8))
            // Slightly larger than the header row, so it stands out; bigger still while blinking.
            .scaleEffect(soon && on ? 1.3 : 1.15)
        }
        .accessibilityElement()
        .accessibilityLabel(L("Income in \(seconds) seconds"))
    }
}
