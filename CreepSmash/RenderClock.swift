import Foundation

/// Time for drawing what moves by itself (stars and grid of the start screen, the blinking income timer).
/// Snapshot tests set a fixed time so their pictures do not depend on the moment they are taken; in the
/// app it is always nil and the real time counts.
enum RenderClock {
    nonisolated(unsafe) static var fixed: Date?

    /// The time to draw at: the fixed one, otherwise the given time of the timeline.
    static func date(_ date: Date) -> Date { fixed ?? date }
}
