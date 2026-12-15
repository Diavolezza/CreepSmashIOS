import Foundation
import CreepSmashCore

/// What the app is asked to do at launch: launch arguments for screenshots, demos and tests in the
/// Simulator, read once from the command line. A plain value, so the parsing is tested on its own
/// (`LaunchScenarioTests`); `RootView` only carries it out.
///
/// -demo (game against the computer, fast-forwarded), -play (normal game against the computer), -resume
/// (continue the saved game), -host CODE / -join CODE / -quick (network game), -multiplayer (multiplayer page),
/// -autopilot, -startWhen N (the host starts its round as soon as N people are in it), -cpu LEVEL (the host's
/// free seats get computers), -records (records page), -sampleProgress (adds made-up games to the records),
/// -landscape (turns an iPad simulator to landscape), -report (evaluation of the last game), -map ID (map of
/// the game), -customMapWorld WORLD (debug builds: the game map as an own map in that world, with -demo or -play).
struct LaunchScenario: Equatable {
    /// The game or round the app starts with.
    enum Start: Equatable {
        case demo
        case play
        case resume
        case host(code: String, startWhen: Int?, computers: Bot.Level?)
        case join(code: String)
        case quick
    }

    /// The arguments as given (also read by `CustomMapLibrary.debugMap`).
    let arguments: [String]

    var start: Start?
    /// "-testGameDemo" (debug builds): a test game on the first own map, played to its end panel.
    var testGameDemo = false
    var mapID: String?
    var landscape = false
    var showRecords = false
    var showReport = false
    var showMultiplayer = false
    /// Opens the multiplayer page this many seconds after the start, like a tap (animation tests).
    var multiplayerAfter: Double?
    /// "-openMapFile PATH" (debug builds): a map file as if opened from Files or AirDrop.
    var openMapFile: String?
    var sampleProgress = false
    /// "-simReport": the autopilot plays a whole game against a hard computer for the evaluation.
    var simulatedReport = false

    // Demo games
    /// "-opponentNames Anna,Bert,Cleo": names of the computer opponents (demo games only).
    var opponentNames: [String]?
    /// "-demoFromStart": no fast-forward, the demo starts at tick 0.
    var demoFromStart = false
    /// "-demoTicks N": fast-forward this far (default 3 minutes).
    var demoTicks = 3_600
    /// "-placing": the build preview of the slow tower over a cell.
    var placing = false
    /// "-selectTower": the panel of the first tower.
    var selectTower = false

    // Online games
    var autopilot = false
    /// "-bundleTicks N": a bundle every N ticks instead of the default (energy measurements).
    var bundleTicks: Int?
    /// "-quitAfter S": give up after S seconds (handover tests).
    var quitAfter: Double?
    /// "-pauseAfter S" pauses after S seconds, "-resumeAfter S" goes on S seconds later.
    var pauseAfter: Double?
    var resumeAfter: Double?
    /// "-rematch" (debug builds): ask for a rematch when the first round is over.
    var rematch = false
    /// "-startLives N" (debug builds): lives in a round this device hosts.
    var startLives: Int?

    /// The arguments of this app start.
    static let current = LaunchScenario(arguments: ProcessInfo.processInfo.arguments)

    init(arguments: [String]) {
        self.arguments = arguments
        func has(_ flag: String) -> Bool { arguments.contains(flag) }
        func value(after flag: String) -> String? {
            guard let i = arguments.firstIndex(of: flag), i + 1 < arguments.count else { return nil }
            return arguments[i + 1]
        }
        if has("-demo") {
            start = .demo
        } else if has("-play") {
            start = .play
        } else if has("-resume") {
            start = .resume
        } else if let code = value(after: "-host") {
            start = .host(code: code, startWhen: value(after: "-startWhen").flatMap(Int.init),
                          computers: value(after: "-cpu").flatMap(Bot.Level.init(rawValue:)))
        } else if let code = value(after: "-join") {
            start = .join(code: code)
        } else if has("-quick") {
            start = .quick
        }
        testGameDemo = has("-testGameDemo")
        mapID = value(after: "-map")
        landscape = has("-landscape")
        showRecords = has("-records")
        showReport = has("-report")
        showMultiplayer = has("-multiplayer")
        multiplayerAfter = value(after: "-multiplayerAfter").flatMap(Double.init)
        openMapFile = value(after: "-openMapFile")
        sampleProgress = has("-sampleProgress")
        simulatedReport = has("-simReport")
        opponentNames = value(after: "-opponentNames").map { $0.split(separator: ",").map(String.init) }
        demoFromStart = has("-demoFromStart")
        if let ticks = value(after: "-demoTicks").flatMap(Int.init) { demoTicks = min(60_000, max(0, ticks)) }
        placing = has("-placing")
        selectTower = has("-selectTower")
        autopilot = has("-autopilot")
        bundleTicks = value(after: "-bundleTicks").flatMap(Int.init)
        quitAfter = value(after: "-quitAfter").flatMap(Double.init)
        pauseAfter = value(after: "-pauseAfter").flatMap(Double.init)
        resumeAfter = value(after: "-resumeAfter").flatMap(Double.init)
        rematch = has("-rematch")
        startLives = value(after: "-startLives").flatMap(Int.init)
    }
}
