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
    @State private var showSetup = false
    /// Number of computer opponents (1–3), as on the setup page.
    @AppStorage("opponents") private var opponents = 1
    @State private var showOptions = false
    @State private var showRecords = false
    @State private var showCredits = false
    @AppStorage(AppLanguage.storageKey) private var languageRaw = ""
    @State private var logoPulse = false

    var body: some View {
        ZStack {
            RetroBackground(paused: showSetup || showRecords || showMultiplayer || showWorkshop)
            VStack(spacing: Theme.s(0)) {
                Spacer(minLength: 8)
                Image("logo")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: Theme.s(720))
                    .scaleEffect(logoPulse ? 1.025 : 1)
                    .shadow(color: Theme.green.opacity(logoPulse ? 0.45 : 0.15), radius: 18)
                    .animation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true), value: logoPulse)
                    .onAppear { logoPulse = true }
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
        .fullScreenCover(isPresented: $showRecords) { HallOfFameView() }
        .fullScreenCover(isPresented: $showWorkshop) {
            MapWorkshopView { map in
                withoutSliding { showWorkshop = false }
                // After the pages have closed: the game replaces the menu.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { onTestGame(map) }
            }
        }
        .sheet(isPresented: $showRules) { RulesView() }
        .fullScreenCover(isPresented: $showTour) { TourView() }
        .sheet(isPresented: $showCredits) { CreditsView() }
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
        .onChange(of: GameCenter.shared.requestedSetup) { openRequestedSetup() }
        .overlay(alignment: .bottomTrailing) {
            // Store screenshots ("-hideVersion") would otherwise show an old version number.
            Text(ProcessInfo.processInfo.arguments.contains("-hideVersion") ? "" : "v" + AppVersion.text)
                .font(Theme.mono(12))
                .foregroundStyle(Theme.dimGreen)
                .padding(.trailing, Theme.s(16))
                .padding(.bottom, Theme.s(6))
                .allowsHitTesting(false)
        }
        .sheet(isPresented: $showOptions) { OptionsView() }
        .fullScreenCover(isPresented: $showMultiplayer, onDismiss: { matchmaker.cancel() }) {
            MultiplayerView(matchmaker: matchmaker, mapID: $mapID, playerName: $playerName,
                          onCancel: { withoutSliding { showMultiplayer = false } })
        }
        .fullScreenCover(isPresented: $showSetup) {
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
        guard let request = GameCenter.shared.requestedSetup else { return }
        GameCenter.shared.requestedSetup = nil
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

struct SetupView: View {
    @Binding var level: Bot.Level
    @Binding var mapID: String
    @Binding var playerName: String
    /// Number of computer opponents (1–3).
    @AppStorage("opponents") private var opponents = 1
    let onStart: () -> Void
    let onCancel: () -> Void

    var body: some View {
        GeometryReader { geometry in
            content(landscape: geometry.size.width > geometry.size.height,
                    // iPhone in landscape: smaller map cards, so the header is not pushed out of the window.
                    cardSize: geometry.size.height < 500 ? Theme.s(130) : Theme.s(170),
                    compact: geometry.size.height < 500)
                .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .background(Theme.background.ignoresSafeArea())
        .onAppear {
            if CustomMapLibrary.anyMap(id: mapID) == nil { mapID = GameMap.all[0].id }
            if CustomMapLibrary.store.own.contains(where: { $0.id == mapID }) { source = .own }
            if CustomMapLibrary.store.friends.contains(where: { $0.id == mapID }) { source = .friends }
            #if DEBUG
            if let i = ProcessInfo.processInfo.arguments.firstIndex(of: "-setupSource"),
               i + 1 < ProcessInfo.processInfo.arguments.count,
               let given = MapSource(rawValue: ProcessInfo.processInfo.arguments[i + 1]) { source = given }
            #endif
        }
    }

    /// Where the maps of the choice come from (own maps only with the feature switch).
    enum MapSource: String, CaseIterable { case builtIn, own, friends }
    @State private var source: MapSource = .builtIn

    private var shownMaps: [GameMap] {
        switch source {
        case .builtIn: GameMap.all
        case .own: CustomMapLibrary.playableMaps(.own)
        case .friends: CustomMapLibrary.playableMaps(.friends)
        }
    }

    private func content(landscape: Bool, cardSize: CGFloat, compact: Bool) -> some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: Theme.s(14)) {
                PageHeader(L("New game vs computer"), onBack: onCancel)
                if Features.customMaps && !compact {
                    Picker(L("Maps"), selection: $source) {
                        Text(L("Built-in")).tag(MapSource.builtIn)
                        Text(L("Own")).tag(MapSource.own)
                        Text(L("From friends")).tag(MapSource.friends)
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: Theme.s(420))
                }
                // iPhone in landscape: the choice of the maps' source beside the cards, so the page keeps its height.
                HStack(spacing: Theme.s(10)) {
                    if Features.customMaps && compact {
                        VStack(spacing: Theme.s(6)) {
                            sourceButton(L("Built-in"), .builtIn)
                            sourceButton(L("Own"), .own)
                            sourceButton(L("From friends"), .friends)
                        }
                        .frame(width: Theme.s(96))
                    }
                    mapStrip(cardSize: cardSize)
                }
                // Name, opponents and difficulty one below the other; the start button beside them
                // in landscape, below them in portrait (iPad), so nothing gets cut off.
                let layout = landscape ? AnyLayout(HStackLayout(spacing: Theme.s(60))) : AnyLayout(VStackLayout(spacing: Theme.s(16)))
                layout {
                    choices
                    startButton
                }
            }
            .padding(.horizontal, Theme.s(24))
            .padding(.vertical, Theme.s(10))
        }
    }

    private func sourceButton(_ title: String, _ value: MapSource) -> some View {
        Button { source = value } label: {
            Text(title).font(Theme.mono(12)).lineLimit(1).minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Theme.s(6))
                .foregroundStyle(source == value ? Color.black : Theme.text)
                .background(RoundedRectangle(cornerRadius: Theme.s(5)).fill(source == value ? Theme.green : Theme.panel))
        }
        .buttonStyle(ClickButtonStyle())
        .accessibilityAddTraits(source == value ? .isSelected : [])
    }

    private func mapStrip(cardSize: CGFloat) -> some View {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: Theme.s(14)) {
                            if shownMaps.isEmpty {
                                Text(source == .own ? L("No playable own maps yet – draw one in the map workshop.")
                                                    : L("No maps from friends yet."))
                                    .font(Theme.mono(14)).foregroundStyle(.gray)
                                    .frame(height: cardSize)
                            }
                            ForEach(shownMaps, id: \.id) { map in
                                MapCard(map: map, selected: map.id == mapID, size: cardSize)
                                    .id(map.id)
                                    .onTapGesture { mapID = map.id }
                            }
                        }
                        .padding(.horizontal, Theme.s(4))
                    }
                    .onAppear { proxy.scrollTo(mapID, anchor: .center) }
                }
    }

    /// Name, opponents and difficulty: labels in one column, the fields equally wide.
    private var choices: some View {
        Grid(alignment: .leading, horizontalSpacing: Theme.s(10), verticalSpacing: Theme.s(8)) {
            GridRow {
                Text(L("Name")).font(Theme.mono(13)).foregroundStyle(.gray).fixedSize()
                PlayerNameField(text: $playerName, width: Theme.s(220))
            }
            GridRow {
                Text(L("Opponents")).font(Theme.mono(13)).foregroundStyle(.gray).fixedSize()
                Picker(L("Opponents"), selection: $opponents) {
                    ForEach(1...3, id: \.self) { Text("\($0)").tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(width: Theme.s(220))
            }
            GridRow {
                Text(L("Difficulty")).font(Theme.mono(13)).foregroundStyle(.gray).fixedSize()
                Picker(L("Difficulty"), selection: $level) {
                    ForEach(Bot.Level.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(width: Theme.s(220))
            }
        }
    }

    private var startButton: some View {
        Button(L("Start game"), action: onStart)
            .buttonStyle(MenuButtonStyle(minWidth: Theme.s(170), shrinks: false))
    }
}

struct MapCard: View {
    let map: GameMap
    let selected: Bool
    var size: CGFloat = 170

    var body: some View {
        VStack(spacing: Theme.s(4)) {
            Image(uiImage: MapThumbnails.image(for: map))
                .resizable()
                .aspectRatio(1, contentMode: .fit)
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: Theme.s(6)))
                .overlay(RoundedRectangle(cornerRadius: Theme.s(6))
                    .stroke(selected ? Theme.green : Color.gray.opacity(0.4), lineWidth: selected ? 3 : 1))
            Text(verbatim: map.isCustom ? map.name : L(key: map.name))
                .font(Theme.mono(13, .bold))
                .foregroundStyle(selected ? Theme.green : Theme.text)
            if size >= 120 {
                // Two lines in every card (the second may be empty), so all cards are equally high. With own
                // maps the tempo takes the place of the path length.
                Text(Features.customMaps ? CustomMapLibrary.tempo(of: map).caption : lengthLabel)
                    .font(Theme.mono(10))
                    .foregroundStyle(.gray)
                Text(verbatim: map.features.isEmpty ? " " : map.features.map(\.label).joined(separator: " · "))
                    .font(Theme.mono(10))
                    .foregroundStyle(Theme.gold)
            }
        }
        .contentShape(Rectangle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var lengthLabel: String {
        switch map.walkLength {
        case ..<45: L("short path")
        case ..<75: L("medium path")
        default: L("long path")
        }
    }
}

extension MapFeature {
    var label: String {
        switch self {
        case .fastLanes: L("fast lanes")
        case .jumps: L("jumps")
        case .loops: L("loops")
        case .uTurns: L("U-turns")
        case .diagonals: L("diagonals")
        }
    }
}

struct RulesView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var showTour = false

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(L("How to play")) { dismiss() }
                .padding(.horizontal, Theme.s(20))
                .padding(.vertical, Theme.s(10))
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.s(14)) {
                    // The introduction of the first start, again – centered above the rules.
                    Button(L("Show introduction again")) { showTour = true }
                        .buttonStyle(MenuButtonStyle(minWidth: 0, shrinks: false))
                        .frame(maxWidth: .infinity)
                    section(L("Goal"), L("Each player has 20 lives. The last player with lives left wins."))
                    section(L("Money"), L("You start with 500 credits. Every 8 seconds your income is added to your credits (200 at the start)."))
                    section(L("Attack"), L("Send creeps to your opponent's board. Every creep you send raises your income for good. If a creep reaches the end of the path, your opponent loses a life – and the creep starts again from the beginning."))
                    section(L("Defend"), L("Build towers next to the path. Creeps you shoot down pay a bounty. Towers can be upgraded and sold for 75 % of their price. Building and upgrading take 2 seconds."))
                    section(L("Maps"), L("Some maps have special sections. On fast lanes (yellow arrows, one per multiple of the speed) creeps run two to four times as fast. Through portals they jump across the board. Where a path runs laps, crosses itself or turns back at a dead end, towers there get the creeps more than once."))
                    section(L("Controls"), L("Your board is on the left, your opponent's on the right. Pick a tower on the left and tap a free cell. Tap a built tower to upgrade it, sell it or change its target. Tap a creep on the right to send one; hold it to keep sending until you let go or your credits run out."))
                    Divider().overlay(Theme.dimGreen)
                    Text(L("Towers")).font(Theme.pixel(14)).foregroundStyle(Theme.green)
                    LexiconTowers()
                    Divider().overlay(Theme.dimGreen)
                    Text("Creeps").font(Theme.pixel(14)).foregroundStyle(Theme.green)
                    LexiconCreeps()
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.visible)
            .background(Theme.background)
        }
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .pageSizedSheet()
        .fullScreenCover(isPresented: $showTour) { TourView() }
    }

    private func section(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.s(4)) {
            Text(title).font(Theme.pixel(12)).foregroundStyle(Theme.green)
            Text(text).font(Theme.mono(15)).foregroundStyle(Theme.text)
        }
    }
}
