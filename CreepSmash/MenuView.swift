import SwiftUI
import CreepSmashCore

/// Opens or closes a full-screen page at once instead of sliding it in: while sliding, the fine lines of
/// the small map pictures shimmered (moving by fractions of a pixel), which looked like flickering.
func withoutSliding(_ change: () -> Void) {
    var transaction = Transaction()
    transaction.disablesAnimations = true
    withTransaction(transaction, change)
}

struct MenuView: View {
    @Environment(ProgressStore.self) private var records
    @Environment(GameCenter.self) private var gameCenter
    @Binding var level: Bot.Level
    @Binding var mapID: String
    @Binding var playerName: String
    @Binding var showMultiplayer: Bool
    let matchmaker: Matchmaker
    let onStart: () -> Void
    let onResume: () -> Void
    /// Test game on an own map from the map workshop.
    var onTestGame: (CustomMap) -> Void = { _ in }
    /// The map workshop (also opened by the app after a test game).
    @Binding var showWorkshop: Bool
    /// An interrupted game against the computer that can be continued.
    @State private var savedGame = SavedGameStore.load()
    @State private var showRules = false
    /// The short introduction (first start).
    @State private var showTour = false
    /// The introduction has slid over the whole start screen: nothing of it can be seen any more.
    @State private var coveredByTour = false
    @State private var showSetup = false
    /// Number of computer opponents (1–3), as on the setup page.
    @AppStorage("opponents") private var opponents = 1
    @State private var showOptions = false
    @State private var showRecords = false
    @State private var showCredits = false
    @AppStorage(AppLanguage.storageKey) private var languageRaw = ""
    @State private var logoPulse = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            RetroBackground(paused: showSetup || showRecords || showMultiplayer || showWorkshop
                            || (showTour && coveredByTour))
            VStack(spacing: Theme.s(0)) {
                Spacer(minLength: 8)
                Image("logo")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: Theme.s(720))
                    .scaleEffect(logoPulse ? 1.025 : 1)
                    .shadow(color: Theme.green.opacity(logoPulse ? 0.45 : 0.15), radius: 18)
                    // With "Reduce Motion" the logo stands still.
                    .animation(reduceMotion ? nil : .easeInOut(duration: 1.6).repeatForever(autoreverses: true),
                               value: logoPulse)
                    .onAppear { logoPulse = !reduceMotion }
                    .onChange(of: reduceMotion) { logoPulse = !reduceMotion }
                    .accessibilityLabel(L("CreepSmash – multiplayer tower defense"))
                Spacer()
                // Both buttons share one width and never shrink their text, so the font size is the same.
                // Side by side where they fit, otherwise one above the other.
                ViewThatFits(in: .horizontal) {
                    VStack(spacing: Theme.s(16)) {
                        continueButton
                        HStack(spacing: Theme.s(24)) { mainButtons }
                    }
                    .frame(maxWidth: Theme.s(580))
                    VStack(spacing: Theme.s(16)) {
                        continueButton
                        mainButtons
                    }
                    .frame(maxWidth: Theme.s(340))
                }
                .padding(.bottom, Theme.s(28))
            }
            .padding(.horizontal, Theme.s(24))
        }
        .overlay(alignment: .topLeading) {
            HStack(spacing: Theme.s(10)) {
                cornerButton(L("Records"), action: { withoutSliding { showRecords = true } }) {
                    Image(systemName: "trophy.fill").foregroundStyle(Theme.gold)
                }
                cornerButton(L("How to play"), action: { showRules = true }) {
                    Image(systemName: "questionmark").foregroundStyle(Theme.text)
                }
                cornerButton(L("Credits"), action: { showCredits = true }) {
                    Image(systemName: "info").foregroundStyle(Theme.text)
                }
                if Features.customMaps {
                    cornerButton(L("Map workshop"), action: { withoutSliding { showWorkshop = true } }) {
                        Image(systemName: "square.grid.3x3.fill").foregroundStyle(Theme.green)
                    }
                }
            }
            .padding(.top, Theme.s(12))
            .padding(.leading, Theme.s(20))
        }
        .overlay(alignment: .topTrailing) {
            HStack(spacing: Theme.s(10)) {
                cornerButton(L("Options"), action: { showOptions = true }) {
                    Image(systemName: "gearshape.fill").foregroundStyle(Theme.text)
                }
                languageButton
            }
            .padding(.top, Theme.s(12))
            .padding(.trailing, Theme.s(20))
        }
        .pageCover(isPresented: $showRecords) { HallOfFameView(lastMode: records.record.lastGame?.mode) }
        .pageSheet(isPresented: $showRules) { RulesView() }
        .pageCover(isPresented: $showTour) { TourView() }
        // The introduction slides in, unlike the other pages: until it surely covers everything, the background
        // moves on. When it closes, `showTour` is false at once: the background moves again before it can be seen.
        .task(id: showTour) {
            coveredByTour = false
            guard showTour, (try? await Task.sleep(for: .seconds(2))) != nil else { return }
            coveredByTour = true
        }
        .pageSheet(isPresented: $showCredits) { CreditsView() }
        // Launch arguments "-credits" and "-setup" open those pages (screenshots).
        .onAppear {
            let arguments = ProcessInfo.processInfo.arguments
            if arguments.contains("-credits") { showCredits = true }
            if arguments.contains("-setup") { showSetup = true }
            if arguments.contains("-rules") { showRules = true }
            if arguments.contains("-options") { showOptions = true }
            // "-workshop" (screenshots): the map workshop.
            if Features.customMaps, arguments.contains("-workshop") { showWorkshop = true }
            // First start: the short introduction ("-tour" shows it again, for screenshots).
            if arguments.contains("-tour")
                || (!UserDefaults.standard.bool(forKey: TourView.seenKey) && !TourView.suppressedByLaunchArguments) {
                showTour = true
            }
            openRequestedSetup()
        }
        // A game asked for from the Games app or a challenge (also one that came during a game: when it ends).
        .onChange(of: gameCenter.requestedSetup) { openRequestedSetup() }
        .overlay(alignment: .bottomTrailing) {
            // Store screenshots ("-hideVersion") would otherwise show an old version number.
            Text(ProcessInfo.processInfo.arguments.contains("-hideVersion") ? "" : "v" + AppVersion.text)
                .font(Theme.mono(12))
                .foregroundStyle(Theme.dimGreen)
                .padding(.trailing, Theme.s(16))
                .padding(.bottom, Theme.s(6))
                .allowsHitTesting(false)
        }
        .pageSheet(isPresented: $showOptions) { OptionsView() }
        .pageCover(isPresented: $showMultiplayer, onDismiss: { matchmaker.cancel() }) {
            MultiplayerView(matchmaker: matchmaker, mapID: $mapID, playerName: $playerName,
                          onCancel: { withoutSliding { showMultiplayer = false } })
        }
        .pageCover(isPresented: $showSetup) {
            SetupView(level: $level, mapID: $mapID, playerName: $playerName,
                      onStart: { withoutSliding { showSetup = false }; onStart() },
                      onCancel: { withoutSliding { showSetup = false } })
        }
    }
}

extension MenuView {
    /// Opens the setup page with the difficulty and number of opponents of an activity or a challenge;
    /// whatever else is open on top of the menu closes.
    private func openRequestedSetup() {
        guard let request = gameCenter.requestedSetup else { return }
        gameCenter.requestedSetup = nil
        if let requested = request.level { level = requested }
        if let requested = request.opponents { opponents = requested }
        let covered = showRecords || showRules || showCredits || showOptions || showMultiplayer
        withoutSliding {
            showRecords = false; showRules = false; showCredits = false; showOptions = false; showMultiplayer = false
            if !covered { showSetup = true }
        }
        // A page cannot open while another one is still closing.
        if covered {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { withoutSliding { showSetup = true } }
        }
    }

    /// Continue the interrupted game (only if there is one), with map, difficulty and game time below.
    @ViewBuilder private var continueButton: some View {
        if let savedGame {
            VStack(spacing: Theme.s(6)) {
                Button(L("Continue game"), action: onResume)
                    .buttonStyle(MenuButtonStyle(color: Theme.gold, minWidth: 0, fill: true, shrinks: false))
                Text(verbatim: savedGame.caption)
                    .font(Theme.mono(13))
                    .foregroundStyle(.gray)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
    }

    /// The two large buttons of the start screen.
    @ViewBuilder private var mainButtons: some View {
        Button(L("Vs computer")) { withoutSliding { showSetup = true } }
            .buttonStyle(MenuButtonStyle(minWidth: 0, fill: true, shrinks: false))
        Button(L("Multiplayer")) { withoutSliding { showMultiplayer = true } }
            .buttonStyle(MenuButtonStyle(minWidth: 0, fill: true, shrinks: false))
    }

    /// Small square button in a corner of the start screen: records, how to play, options, language.
    private func cornerButton(_ label: String, action: @escaping () -> Void,
                              @ViewBuilder icon: () -> some View) -> some View {
        Button(action: action) {
            icon()
                .font(.system(size: Theme.s(20), weight: .bold))
                .frame(width: Theme.s(28), height: Theme.s(28))
                .padding(Theme.s(6))
                .background(RoundedRectangle(cornerRadius: Theme.s(6)).fill(Color.black))
                .overlay(RoundedRectangle(cornerRadius: Theme.s(6)).stroke(Theme.dimGreen, lineWidth: Theme.s(2)))
        }
        .buttonStyle(ClickButtonStyle())
        .accessibilityLabel(label)
    }

    /// Flag: shows the current language, a tap switches to the other one.
    private var languageButton: some View {
        let language = AppLanguage.current
        return cornerButton(language == .de ? "Sprache: Deutsch – auf Englisch umschalten"
                                            : "Language: English – switch to German",
                            action: { languageRaw = language.other.rawValue }) {
            Text(language.flag).font(.system(size: Theme.s(24)))
        }
    }
}
