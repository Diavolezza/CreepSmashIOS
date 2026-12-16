import SwiftUI
import CreepSmashCore

// The app's services and how they reach the code that uses them. `AppServices.live` is the composition
// root: the only place that names the shared instances. Models get the services through their
// initializers (as the small protocols below, so tests can hand in their own); views read the
// observable ones from the SwiftUI environment, which `RootView` fills.

/// The player's record on this device: statistics, achievements, leaderboard.
@MainActor
protocol RecordKeeping: AnyObject {
    var record: PlayerRecord { get }
    func add(_ summary: GameSummary, playerName: String) -> PlayerRecord.Outcome
}

/// The sounds of a running game.
@MainActor
protocol GameSounds: AnyObject {
    func handle(_ events: [GameEvent], game: Game, me: Int)
}

/// What rounds and their records need from Game Center.
@MainActor
protocol GameCenterRounds: AnyObject {
    /// Leaderboards and achievements after a game that counts.
    func report(_ summary: GameSummary, record: PlayerRecord)
    /// An online round is over (or was never started): Game Center may start the next one.
    func endOnlineRound()
    /// The host of an online round looks for more players.
    func addPlayers(to session: GameCenterSession)
    /// Stops a search for players.
    func cancelSearch(_ session: GameCenterSession?)
}

extension ProgressStore: RecordKeeping {}
extension SoundManager: GameSounds {}
extension GameCenter: GameCenterRounds {}

/// What a game needs from outside: its record, Game Center and the sounds.
@MainActor
struct GameServices {
    let records: any RecordKeeping
    let gameCenter: any GameCenterRounds
    let sounds: any GameSounds
}

/// All services of the app, put together once.
@MainActor
struct AppServices {
    let gameCenter: GameCenter
    let records: ProgressStore
    let sounds: SoundManager
    let music: MusicPlayer
    let workshopRoute: WorkshopRoute
    let mapInbox: MapInbox

    var game: GameServices { GameServices(records: records, gameCenter: gameCenter, sounds: sounds) }

    static let live: AppServices = {
        let services = AppServices(gameCenter: .shared, records: .shared, sounds: .shared, music: .shared,
                                   workshopRoute: .shared, mapInbox: .shared)
        services.gameCenter.records = services.records
        services.mapInbox.soundEffects = services.sounds
        return services
    }()
}

extension View {
    /// Hands the observable services to the views below.
    func services(_ services: AppServices) -> some View {
        environment(services.gameCenter)
            .environment(services.records)
            .environment(services.workshopRoute)
            .environment(services.mapInbox)
            .environment(\.soundEffects, services.sounds)
            .environment(\.music, services.music)
    }
}

extension EnvironmentValues {
    /// Sound effects outside the game (button clicks, the volume sample); nil (silent) unless the app
    /// sets them, as in previews and tests.
    @Entry var soundEffects: SoundManager? = nil
    /// The background music, for the options; nil unless the app sets it.
    @Entry var music: MusicPlayer? = nil
}

extension View {
    /// The services and the chosen language for a page that opens above the others. On the Mac
    /// ("Designed for iPad") a sheet or full-screen page does not always get the environment of the view
    /// that opens it, and the first `@Environment(GameCenter.self)` in it stops the app (crash report of
    /// 1.2.15 on macOS). So every page gets them again here.
    func presentedPage() -> some View {
        services(.live)
            .environment(\.locale, AppLanguage.current.locale)
    }

    /// `sheet(isPresented:)` whose page gets the services again (see `presentedPage`).
    func pageSheet<Content: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil,
                                  @ViewBuilder content: @escaping () -> Content) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) { content().presentedPage() }
    }

    /// `fullScreenCover(isPresented:)` whose page gets the services again (see `presentedPage`).
    func pageCover<Content: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil,
                                  @ViewBuilder content: @escaping () -> Content) -> some View {
        fullScreenCover(isPresented: isPresented, onDismiss: onDismiss) { content().presentedPage() }
    }

    /// `fullScreenCover(item:)` whose page gets the services again (see `presentedPage`).
    func pageCover<Item: Identifiable, Content: View>(item: Binding<Item?>, onDismiss: (() -> Void)? = nil,
                                                      @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        fullScreenCover(item: item, onDismiss: onDismiss) { content($0).presentedPage() }
    }
}
