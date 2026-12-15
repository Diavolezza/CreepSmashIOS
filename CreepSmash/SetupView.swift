import SwiftUI
import CreepSmashCore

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
                    cardSize: geometry.size.height < 500 ? Theme.s(130) : Theme.s(170))
                .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .background(Theme.background.ignoresSafeArea())
        .onAppear {
            if CustomMapLibrary.anyMap(id: mapID) == nil { mapID = GameMap.all[0].id }
        }
    }

    /// Where maps come from (own maps only with the feature switch); the copy choice of the workshop uses it too.
    enum MapSource: String, CaseIterable { case builtIn, own, friends }

    /// All maps in one row: built-in first, then own maps, then those from friends; empty groups are left out.
    private var groups: [(source: MapSource, title: String, maps: [GameMap])] {
        let all: [(MapSource, String, [GameMap])] = [
            (.builtIn, L("Built-in"), GameMap.all),
            (.own, L("Own"), CustomMapLibrary.playableMaps(.own)),
            (.friends, L("From friends"), CustomMapLibrary.playableMaps(.friends)),
        ]
        return all.filter { !$0.2.isEmpty }.map { (source: $0.0, title: $0.1, maps: $0.2) }
    }

    private func content(landscape: Bool, cardSize: CGFloat) -> some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            VStack(spacing: Theme.s(14)) {
                PageHeader(L("New game vs computer"), onBack: onCancel)
                mapStrip(cardSize: cardSize)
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

    private func mapStrip(cardSize: CGFloat) -> some View {
        let groups = groups
        // Group names only where there is more than the built-in maps (App Store builds: never).
        let titled = groups.count > 1
        return ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: Theme.s(22)) {
                    ForEach(groups, id: \.source) { group in
                        VStack(alignment: .leading, spacing: Theme.s(3)) {
                            if titled {
                                Text(group.title).font(Theme.mono(11)).foregroundStyle(.gray)
                            }
                            HStack(alignment: .top, spacing: Theme.s(14)) {
                                ForEach(group.maps, id: \.id) { map in
                                    MapCard(map: map, selected: map.id == mapID, size: cardSize)
                                        .id(map.id)
                                        .onTapGesture { mapID = map.id }
                                }
                            }
                        }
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
