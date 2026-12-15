import SwiftUI
import UIKit
import CreepSmashCore

@main
struct CreepSmashApp: App {
    init() {
        // Retro fonts also in the system bars and controls (navigation bar of the sheets, segmented picker).
        // Sheet titles at least as large as the text below them: large on the iPad, and on an iPhone with a
        // large display that is regular in both directions (inner display of the iPhone Duo).
        let iPad = UIDevice.current.userInterfaceIdiom == .pad
        Self.styleBars(UINavigationBar.appearance(), UISegmentedControl.appearance(), large: iPad)
        if !iPad {
            let regular = UITraitCollection { traits in
                traits.horizontalSizeClass = .regular
                traits.verticalSizeClass = .regular
            }
            Self.styleBars(UINavigationBar.appearance(for: regular), UISegmentedControl.appearance(for: regular),
                           large: true)
        }
        SoundManager.shared.prepareSession()
        MapThumbnails.preload()
        CustomMapLibrary.prepare()
        NetLog.log("app start")
    }

    /// Navigation bar and segmented control in the retro fonts, in the small (iPhone) or large (iPad) size.
    private static func styleBars(_ navigation: UINavigationBar, _ segmented: UISegmentedControl, large: Bool) {
        let bar = UINavigationBarAppearance()
        bar.configureWithOpaqueBackground()
        bar.backgroundColor = .black
        if let pixel = UIFont(name: "PressStart2P-Regular", size: large ? 22 : 15) {
            bar.titleTextAttributes = [.font: pixel, .foregroundColor: UIColor(Theme.green)]
        }
        if let mono = UIFont(name: "VT323-Regular", size: large ? 30 : 22) {
            let item = UIBarButtonItemAppearance()
            item.normal.titleTextAttributes = [.font: mono]
            bar.buttonAppearance = item
            bar.doneButtonAppearance = item
            segmented.setTitleTextAttributes([.font: mono], for: .normal)
        }
        navigation.standardAppearance = bar
        navigation.scrollEdgeAppearance = bar
        navigation.compactAppearance = bar
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .tint(Theme.green)
        }
    }
}

struct RootView: View {
    @State private var controller: GameController?
    @State private var matchmaker = Matchmaker()
    @State private var showMultiplayer = false
    @State private var showRecords = false
    @State private var showReport = false
    /// The map workshop on the start screen (own maps).
    @State private var showWorkshop = false
    @State private var handledLaunchArguments = false
    /// Continuing a saved game: share of it replayed so far (nil = not loading).
    @State private var resumeProgress: Double?
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("botLevel") private var level: Bot.Level = .normal
    @AppStorage("map") private var mapID = GameMap.blue.id
    @AppStorage("playerName") private var playerName = ""
    /// Number of computer opponents (1–3); also launch argument "-opponents 3".
    @AppStorage("opponents") private var opponents = 1
    /// Chosen language (empty = device language). Changing it rebuilds all views in the new language.
    @AppStorage(AppLanguage.storageKey) private var languageRaw = ""

    var body: some View {
        GeometryReader { geo in
            // Text and control sizes follow the window (larger on the iPad); a change rebuilds the views.
            let scale = Theme.scale(for: geo.size)
            let _ = { Theme.scale = scale }()
            content
                .id("\(languageRaw)-\(scale)")
        }
        .background(Theme.background.ignoresSafeArea())
        // Background music only while the app is in front.
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { MusicPlayer.shared.update() } else if phase == .background { MusicPlayer.shared.stop() }
        }
    }

    @ViewBuilder private var content: some View {
        Group {
            if let controller {
                GameScreen(controller: controller,
                           onRestart: { startGame() },
                           onExit: {
                               // From a test game back to the editor of that map.
                               if let map = controller.testMap {
                                   let route = WorkshopRoute.shared
                                   route.reopenWithMap = route.toListAfterTest ? nil : map.id
                                   route.toListAfterTest = false
                                   // Straight back: the workshop covers the menu as it takes the game's place.
                                   withoutSliding {
                                       showWorkshop = true
                                       self.controller = nil
                                   }
                                   return
                               }
                               self.controller = nil
                           })
                    .id(ObjectIdentifier(controller))
            } else {
                MenuView(level: $level, mapID: $mapID, playerName: $playerName, showMultiplayer: $showMultiplayer,
                         matchmaker: matchmaker, onStart: { startGame() }, onResume: { resumeGame() },
                         onTestGame: { startTestGame($0) }, showWorkshop: $showWorkshop)
                    .overlay { if let resumeProgress { loadingOverlay(resumeProgress) } }
            }
        }
        .environment(\.locale, AppLanguage.current.locale)
        // Map files (own maps): checked at once, shown when no game is running.
        .onOpenURL { url in MapInbox.shared.open(url) }
        // An opened file goes to the window that is there (iPad): no second window with a new menu.
        .handlesExternalEvents(preferring: ["*"], allowing: ["*"])
        .onChange(of: controller == nil, initial: true) { _, menu in MapInbox.shared.gameRunning = !menu }
        .fullScreenCover(isPresented: $showRecords) { HallOfFameView() }
        // The workshop sits above menu and game alike, so going to a test game and back never shows the
        // start screen in between: the game starts under the workshop, then the workshop closes.
        .fullScreenCover(isPresented: $showWorkshop) {
            MapWorkshopView { map in
                startTestGame(map)
                withoutSliding { showWorkshop = false }
            }
        }
        .fullScreenCover(isPresented: $showReport) {
            if let last = ProgressStore.shared.record.lastGame { GameReportView(summary: last, myName: displayName) }
        }
        .onAppear {
            matchmaker.onMatch = { match, session in startOnline(match, gameCenter: session) }
            // A round found through Game Center: its lobby runs like one nearby.
            GameCenter.shared.onMatch = { session in
                withoutSliding { showMultiplayer = true }
                matchmaker.gameCenter(session, name: networkName)
            }
            // Game Center looks for players (random opponents, a code): the multiplayer page shows it.
            GameCenter.shared.onSearching = { kind in
                withoutSliding { showMultiplayer = true }
                matchmaker.searchingOnline(kind)
            }
            GameCenter.shared.onSearchFailed = { message in matchmaker.onlineFailed(message) }
            // onAppear fires again after a language switch; launch arguments count only once.
            guard !handledLaunchArguments else { return }
            handledLaunchArguments = true
            GameCenter.shared.authenticate()
            handleLaunchArguments()
        }
    }

    private var displayName: String {
        let name = PlayerName.current(typed: playerName)
        return name.isEmpty ? L("You") : name
    }

    /// Name sent to the other device (the Game Center name when signed in); empty without a name, it then
    /// shows "Opponent".
    private var networkName: String { PlayerName.current(typed: playerName) }

    /// Continues the saved game: replays it in the background (a few seconds for a long game), then shows it paused.
    private func resumeGame() {
        guard resumeProgress == nil, let saved = SavedGameStore.load() else { return }
        if let text = saved.mapText, let custom = try? CustomMap.parse(text) { CustomMapLibrary.register(custom) }
        let mode = saved.mode
        resumeProgress = 0
        Task.detached(priority: .userInitiated) {
            var stats = GameStats(me: 0, mode: mode)
            var reported = 0
            let match = LocalMatch(restoring: saved) { game in
                stats.observe(game)
                if game.tick - reported >= 400 {
                    reported = game.tick
                    let fraction = Double(game.tick) / Double(max(1, saved.tick))
                    Task { @MainActor in if resumeProgress != nil { resumeProgress = fraction } }
                }
            }
            let collected = stats
            await MainActor.run {
                resumeProgress = nil
                guard let match else { SavedGameStore.clear(); return }
                let controller = GameController(match: match, mode: mode, stats: collected)
                controller.isPaused = true
                self.controller = controller
            }
        }
    }

    private func loadingOverlay(_ progress: Double) -> some View {
        ZStack {
            Color.black.opacity(0.75).ignoresSafeArea()
            VStack(spacing: Theme.s(12)) {
                Text(L("Loading game …")).font(Theme.pixel(14)).foregroundStyle(Theme.green)
                ProgressView(value: progress)
                    .tint(Theme.green)
                    .frame(width: Theme.s(260))
            }
        }
    }

    private func startGame(demo: Bool = false) {
        controller?.stop()
        // A new game against the computer replaces an interrupted one.
        if !demo { SavedGameStore.clear() }
        var map = CustomMapLibrary.anyMap(id: mapID) ?? .blue
        #if DEBUG
        if let custom = CustomMapLibrary.debugMap(copying: map, arguments: ProcessInfo.processInfo.arguments) { map = custom }
        #endif
        let count = min(3, max(1, opponents))
        var names = count == 1 ? ["Computer · " + level.label] : (1...count).map { "CPU\($0)" }
        // Screenshots of the opponent chips: "-opponentNames Anna,Bert,Cleo" (demo games only).
        let arguments = ProcessInfo.processInfo.arguments
        if demo, let i = arguments.firstIndex(of: "-opponentNames"), i + 1 < arguments.count {
            let given = arguments[i + 1].split(separator: ",").map(String.init)
            if given.count == count { names = given }
        }
        let match = LocalMatch(map: map, playerName: displayName, opponents: Array(repeating: level, count: count),
                               opponentNames: names,
                               seed: UInt64.random(in: 1...UInt64.max),
                               mapText: map.isCustom ? CustomMapLibrary.customMap(for: map).canonicalText : nil)
        // Demo games (autopilot) do not count for statistics and achievements.
        let mode: GameMode = count == 1 ? .computer(level) : .computerGroup(level, opponents: count)
        let controller = GameController(match: match, mode: demo ? nil : mode)
        if demo {
            controller.autopilot = Bot(player: match.localPlayer, level: .normal, map: map)
            // "-demoFromStart": no fast-forward, the game starts at tick 0 (energy measurement, comparable to an online game).
            if !ProcessInfo.processInfo.arguments.contains("-demoFromStart") {
                // "-demoTicks N": fast-forward N ticks instead of 3 minutes (later game states for screenshots).
                let ticks = arguments.firstIndex(of: "-demoTicks").flatMap { i in arguments.dropFirst(i + 1).first }
                    .flatMap(Int.init).map { min(60_000, max(0, $0)) } ?? 3_600
                controller.fastForward(ticks: ticks)
            }
            // "-placing": show the build preview of the slow tower over a cell (screenshots).
            if ProcessInfo.processInfo.arguments.contains("-placing") {
                controller.selection = .placing(.slow)
                controller.aimCell = GridPoint(x: 9, y: 11)
            }
            // "-selectTower": open the panel of the first tower (screenshots).
            if ProcessInfo.processInfo.arguments.contains("-selectTower"),
               let tower = controller.game.players[match.localPlayer].towers.first {
                controller.selection = .tower(id: tower.id)
            }
        }
        self.controller = controller
    }

    /// Test game from the map workshop: against one computer (Normal) on the own map; it counts for nothing
    /// and is not saved, and when it ends the map is marked as played.
    private func startTestGame(_ custom: CustomMap) {
        guard let map = try? custom.gameMap() else { return }
        controller?.stop()
        CustomMapLibrary.register(custom)
        let match = LocalMatch(map: map, playerName: displayName, opponents: [.normal],
                               opponentNames: ["Computer · " + Bot.Level.normal.label],
                               seed: UInt64.random(in: 1...UInt64.max), mapText: custom.canonicalText)
        let controller = GameController(match: match, mode: .computer(.normal))
        controller.testMap = custom
        self.controller = controller
    }

    private func startOnline(_ match: NetworkMatch, gameCenter: GameCenterSession? = nil) {
        withoutSliding { showMultiplayer = false }
        // A game still on screen ends here (also its connection).
        controller?.leave()
        let autopilot = ProcessInfo.processInfo.arguments.contains("-autopilot")
        // Energy measurements: "-bundleTicks N" sends a bundle every N ticks instead of the default.
        let launch = ProcessInfo.processInfo.arguments
        if let i = launch.firstIndex(of: "-bundleTicks"), i + 1 < launch.count, let n = Int(launch[i + 1]) {
            match.bundleTicks = n
        }
        let controller = GameController(match: match, mode: autopilot ? nil : .online)
        controller.gameCenter = gameCenter
        // Rematch: the new game replaces this one on the same connections.
        controller.onRematch = { next, session in startOnline(next, gameCenter: session) }
        if autopilot {
            controller.autopilot = Bot(player: match.localPlayer, level: .normal, map: match.game.map)
        }
        self.controller = controller
        // Safety net: a page that should have closed can stay in front of the game (it opened while another
        // one was closing) – the player sees the menu while the game runs behind it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak controller] in
            guard let controller, self.controller === controller else { return }
            Self.closePagesAboveGame()
        }
        // Tests of the pause in the Simulator: "-pauseAfter 15" pauses after 15 s, "-resumeAfter 10" goes on 10 s later.
        let args = ProcessInfo.processInfo.arguments
        func seconds(_ flag: String) -> Double? {
            guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
            return Double(args[i + 1])
        }
        // Handover tests: "-quitAfter 30" leaves the game after 30 s, as with "Give up".
        if let quitAfter = seconds("-quitAfter") {
            DispatchQueue.main.asyncAfter(deadline: .now() + quitAfter) { [weak controller] in
                guard let controller, self.controller === controller else { return }
                controller.quit()
                self.controller = nil
            }
        }
        if let pauseAfter = seconds("-pauseAfter") {
            let resumeAfter = seconds("-resumeAfter")
            DispatchQueue.main.asyncAfter(deadline: .now() + pauseAfter) { [weak controller] in
                controller?.setPaused(true)
                if let resumeAfter {
                    DispatchQueue.main.asyncAfter(deadline: .now() + resumeAfter) { controller?.setPaused(false) }
                }
            }
        }
        #if DEBUG
        // Scenario tests (./build.sh scenario): "-rematch" asks for a rematch as soon as the first round is
        // over for this device, as with a tap on "Rematch" (once per app start).
        if args.contains("-rematch"), !Self.rematchAsked {
            Self.rematchAsked = true
            askForRematchWhenOver(controller)
        }
        #endif
    }

    #if DEBUG
    private static var rematchAsked = false

    private func askForRematchWhenOver(_ controller: GameController) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            guard self.controller === controller else { return }
            if controller.game.isFinished || controller.game.players[controller.me].isDead {
                // A few seconds on the result first, so the script can take a screenshot of it.
                NetLog.log("scenario: round over at tick \(controller.game.tick), rematch in 5 s")
                DispatchQueue.main.asyncAfter(deadline: .now() + 5) { controller.requestRematch() }
            } else {
                askForRematchWhenOver(controller)
            }
        }
    }
    #endif

    /// Closes whatever is still shown above the root view (the game has just started, it has opened nothing yet).
    private static func closePagesAboveGame() {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        for window in scenes.flatMap(\.windows) where window.isKeyWindow {
            guard let root = window.rootViewController, let page = root.presentedViewController,
                  !page.isBeingDismissed else { continue }
            NetLog.log("closing a page left above the game: \(type(of: page))")
            root.dismiss(animated: false)
        }
    }

    /// Launch arguments for screenshots and tests in the Simulator:
    /// -demo (game against the computer, fast-forwarded), -host CODE / -join CODE / -quick (network game), -multiplayer (multiplayer page), -autopilot,
    /// -startWhen N (the host starts its round as soon as N people are in it), -cpu LEVEL (the host's free seats get computers),
    /// -records (records page), -sampleProgress (adds made-up games to the records),
    /// -landscape (turns an iPad simulator to landscape), -report (evaluation of the last game), -map ID (map of the game),
    /// -play (normal game against the computer), -resume (continue the saved game),
    /// -customMapWorld WORLD (debug builds: the game map as an own map in that world, with -demo or -play).
    private func handleLaunchArguments() {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-landscape") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene
                scene?.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight))
            }
        }
        func value(after flag: String) -> String? {
            guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
            return args[i + 1]
        }
        #if DEBUG
        // A map file as if opened from Files or AirDrop (path in the app's container or on the Mac).
        if let path = value(after: "-openMapFile") { MapInbox.shared.open(URL(fileURLWithPath: path)) }
        #endif
        if args.contains("-sampleProgress") {
            // Screenshots of the records page: a few made-up games (simulator only).
            // The course of the last made-up game: income grows, lives drop towards the end.
            // The game ends 80 % into the last round (as real games do).
            let course = (0...37).map { k in
                GameSample(tick: 100 + min(k, 36) * 300 + (k > 36 ? 240 : 0), myIncome: 200 + k * k * 9 + k * 40, opponentIncome: 200 + k * k * 8 + k * 25,
                           myLives: max(14, 20 - max(0, k - 26) / 2), opponentLives: max(0, 20 - max(0, k - 22) * 2),
                           myDamage: k * k * k * 40, opponentDamage: k * k * k * 33,
                           myHealthSent: k * k * k * 38, opponentHealthSent: k * k * k * 36,
                           players: [
                               PlayerSample(income: 200 + k * k * 9 + k * 40, lives: max(14, 20 - max(0, k - 26) / 2),
                                            damage: k * k * k * 40, healthSent: k * k * k * 38,
                                            arrived: k * k * k * 42, capacity: 5_000 + k * k * 450),
                               PlayerSample(income: 200 + k * k * 8 + k * 25, lives: max(0, 20 - max(0, k - 22) * 2),
                                            damage: k * k * k * 33, healthSent: k * k * k * 36,
                                            arrived: k * k * k * 40, capacity: 4_000 + k * k * 380),
                           ])
            }
            for i in 0..<14 {
                let level = Bot.Level.allCases[i % 3]
                let summary = GameSummary(mode: .computer(level), mapID: GameMap.all[i % GameMap.all.count].id,
                                          won: i % 4 != 3, durationTicks: (420 + i * 37) * 20, livesLeft: 20 - i % 7,
                                          livesLost: i % 7, maxIncome: 1_500 + i * 900, creepsSent: 60 + i * 9,
                                          creepsKilled: 80 + i * 13, towersBuilt: 9 + i, builtUltimate: i > 10,
                                          sentColossus: false, samples: i == 13 ? course : [],
                                          date: Date().addingTimeInterval(Double(-i) * 86_400),
                                          opponentName: "Computer · " + level.label,
                                          damageDealt: i == 13 ? 36 * 36 * 36 * 40 : nil,
                                          healthSent: i == 13 ? 36 * 36 * 36 * 38 : nil,
                                          playerNames: i == 13 ? [displayName, "Computer · " + level.label] : nil,
                                          me: i == 13 ? 0 : nil,
                                          towerValue: i == 13 ? 38_500 : nil,
                                          defense: i == 13 ? [
                                              DefenseRecord(healthArrived: 2_050_000, healthStopped: 1_930_000, towerSpent: 41_200,
                                                            earned: 410_000, zombieTowers: 0, zombieValue: 0, capacity: 5_400_000),
                                              DefenseRecord(healthArrived: 1_980_000, healthStopped: 1_610_000, towerSpent: 47_900,
                                                            earned: 380_000, zombieTowers: 0, zombieValue: 0, capacity: 2_900_000),
                                          ] : nil)
                _ = ProgressStore.shared.add(summary, playerName: displayName)
            }
        }
        if args.contains("-simReport") {
            // Screenshots of the evaluation with a real course: the autopilot plays a whole game against a
            // hard computer before the app shows anything (takes some seconds).
            let map = GameMap.named(value(after: "-map") ?? "") ?? .rennbahn
            let match = LocalMatch(map: map, playerName: displayName, opponents: [.hard], seed: 2)
            var pilot = Bot(player: 0, level: .hard, map: map, style: Bot.Style.varied(count: 2, seed: 3)[1])
            var stats = GameStats(me: 0, mode: .computer(.hard))
            while !match.game.isFinished && match.game.tick < 30 * 60 * 20 {
                for command in pilot.think(game: match.game) { match.issue(command) }
                match.advance()
                stats.observe(match.game)
            }
            _ = ProgressStore.shared.add(stats.summary(game: match.game, won: match.game.winner == 0,
                                                       opponentName: "Computer · " + Bot.Level.hard.label),
                                         playerName: displayName)
        }
        if let id = value(after: "-map"), GameMap.named(id) != nil { mapID = id }
        if args.contains("-records") { showRecords = true }
        if args.contains("-report") { showReport = true }
        #if DEBUG
        // "-testGameDemo" (screenshots): a test game on the first playable own map, played by the autopilot
        // until it is over, then the end panel of a test game.
        if args.contains("-testGameDemo"), let entry = CustomMapLibrary.store.own.first(where: \.isValid) {
            startTestGame(entry.map)
            if let controller {
                controller.autopilot = Bot(player: controller.me, level: .easy, map: controller.game.map)
                controller.fastForward(ticks: 40_000)
                controller.autopilot = nil
            }
            return
        }
        #endif
        if args.contains("-demo") {
            startGame(demo: true)
        } else if args.contains("-play") {
            startGame()
        } else if args.contains("-resume") {
            resumeGame()
        } else if let code = value(after: "-host") {
            matchmaker.autoStartPeople = value(after: "-startWhen").flatMap(Int.init)
            matchmaker.autoStartComputers = value(after: "-cpu").flatMap(Bot.Level.init(rawValue:))
            matchmaker.host(mapID: mapID, name: networkName, code: Matchmaker.normalize(code))
        } else if let code = value(after: "-join") {
            matchmaker.join(code: code, name: networkName)
        } else if args.contains("-quick") {
            matchmaker.quick(name: networkName)
        }
        // Also together with -quick / -join / -host, to see the search or the lobby (screenshots).
        if args.contains("-multiplayer") { showMultiplayer = true }
        // Opens the page a few seconds after the start, like a tap on the button (animation tests).
        if let delay = value(after: "-multiplayerAfter").flatMap(Double.init) {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { withoutSliding { showMultiplayer = true } }
        }
    }
}
