import SwiftUI
import CreepSmashCore

/// "Map workshop": the player's own maps and the maps from friends; new maps, copies, the editor and
/// test games start here. Only with `Features.customMaps`.
struct MapWorkshopView: View {
    @Environment(\.dismiss) private var dismiss
    /// Starts a test game on a saved, valid own map (the workshop closes).
    let onTestGame: (CustomMap) -> Void

    @State private var list: CustomMapStore.List = .own
    @State private var own: [CustomMapStore.Entry] = []
    @State private var friends: [CustomMapStore.Entry] = []
    @State private var editing: EditorTarget?
    @State private var choosingCopy = false
    @State private var deleting: CustomMapStore.Entry?

    var body: some View {
        VStack(spacing: Theme.s(12)) {
            PageHeader(L("Map workshop"), onBack: { withoutSliding { dismiss() } })
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.s(14)) {
                    listPicker.frame(width: Theme.s(380))
                    Spacer(minLength: 0)
                    newButtons
                }
                VStack(spacing: Theme.s(10)) {
                    listPicker
                    HStack(spacing: Theme.s(14)) { newButtons }
                }
            }
            ScrollView {
                let entries = list == .own ? own : friends
                if entries.isEmpty {
                    Text(list == .own ? L("No maps yet. Draw a new one, or start from a copy of a built-in map.")
                                      : L("No maps from friends yet. Maps your friends share with you appear here."))
                        .font(Theme.mono(15)).foregroundStyle(.gray)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.top, Theme.s(40))
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: Theme.s(330)), spacing: Theme.s(14))], spacing: Theme.s(14)) {
                        ForEach(entries, id: \.id) { card($0) }
                    }
                }
            }
            Text(L("Games on own maps don't count for records, leaderboards or achievements."))
                .font(Theme.mono(12)).foregroundStyle(.gray)
        }
        .padding(.horizontal, Theme.s(20))
        .padding(.vertical, Theme.s(10))
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onAppear {
            reload()
            // Back from a test game: straight into the editor again.
            if let id = WorkshopRoute.shared.reopenWithMap {
                WorkshopRoute.shared.reopenWithMap = nil
                if let entry = own.first(where: { $0.id == id }) { edit(entry.id, entry.map) }
            }
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-workshopEditor"), let entry = own.first {
                edit(entry.id, entry.map)
            }
            #endif
        }
        .fullScreenCover(item: $editing, onDismiss: reload) { target in
            MapEditorView(id: target.mapID, map: target.map) { map in
                withoutSliding { editing = nil }
                onTestGame(map)
            }
        }
        .sheet(isPresented: $choosingCopy) { copyChooser }
        .confirmationDialog(L("Delete this map?"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible, presenting: deleting) { entry in
            Button(L("Delete “\(entry.map.name)”"), role: .destructive) {
                CustomMapLibrary.store.delete(id: entry.id, from: list)
                reload()
            }
            Button(L("Cancel"), role: .cancel) {}
        }
    }

    private var listPicker: some View {
        Picker(L("Maps"), selection: $list) {
            Text(L("My maps (\(own.count))")).tag(CustomMapStore.List.own)
            Text(L("From friends (\(friends.count))")).tag(CustomMapStore.List.friends)
        }
        .pickerStyle(.segmented)
    }

    @ViewBuilder private var newButtons: some View {
        Button(L("+ New map")) { edit(nil, CustomMap(name: "", path: [])) }
            .buttonStyle(MenuButtonStyle(minWidth: 0, shrinks: false))
        Button(L("Copy of a map")) { choosingCopy = true }
            .buttonStyle(MenuButtonStyle(color: Theme.text, minWidth: 0, shrinks: false))
    }

    private func reload() {
        own = CustomMapLibrary.store.own
        friends = CustomMapLibrary.store.friends
    }

    private func edit(_ id: String?, _ map: CustomMap) {
        withoutSliding { editing = EditorTarget(mapID: id, map: map) }
    }

    // MARK: Cards

    private func card(_ entry: CustomMapStore.Entry) -> some View {
        let game = try? entry.map.gameMap()
        let played = CustomMapLibrary.store.isPlayed(entry.id)
        let size = Theme.s(112)
        return HStack(alignment: .top, spacing: Theme.s(12)) {
            Group {
                if let game {
                    Image(uiImage: MapThumbnails.image(for: game)).resizable()
                } else if let draft = CustomMapLibrary.draftImage(entry.map, size: MapRenderer.thumbnailSize / 2) {
                    Image(uiImage: draft).resizable()
                } else {
                    Color.gray.opacity(0.2)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: Theme.s(6)))
            .overlay(RoundedRectangle(cornerRadius: Theme.s(6)).stroke(Color.gray.opacity(0.4), lineWidth: 1))
            VStack(alignment: .leading, spacing: Theme.s(3)) {
                Text(verbatim: entry.map.name.isEmpty ? L("(no name)") : entry.map.name)
                    .font(Theme.mono(16, .bold)).foregroundStyle(Theme.text).lineLimit(1)
                Text(verbatim: details(entry.map, game))
                    .font(Theme.mono(12)).foregroundStyle(.gray).lineLimit(2)
                if let game {
                    Text(CustomMapLibrary.tempo(of: game).caption).font(Theme.mono(12)).foregroundStyle(Theme.gold)
                }
                status(entry, game: game, played: played)
                Spacer(minLength: Theme.s(2))
                actions(entry, game: game, played: played)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(Theme.s(10))
        .background(RoundedRectangle(cornerRadius: Theme.s(8)).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: Theme.s(8)).stroke(Theme.dimGreen.opacity(0.6), lineWidth: 1))
    }

    private func details(_ map: CustomMap, _ game: GameMap?) -> String {
        var parts = [L("Length \(map.walkLength)"), map.world.label]
        if let game { parts += game.features.map(\.label) }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder private func status(_ entry: CustomMapStore.Entry, game: GameMap?, played: Bool) -> some View {
        if list == .friends {
            EmptyView()
        } else if game == nil {
            Label(L("Draft – not playable yet"), systemImage: "pencil").foregroundStyle(Theme.warning)
                .font(Theme.mono(12))
        } else if played {
            Label(L("Test game played – can be shared"), systemImage: "checkmark.circle.fill").foregroundStyle(Theme.green)
                .font(Theme.mono(12))
        } else {
            Label(L("No test game yet"), systemImage: "circle").foregroundStyle(.gray)
                .font(Theme.mono(12))
        }
    }

    /// The actions of a card: with labels where they fit, otherwise only the symbols.
    private func actions(_ entry: CustomMapStore.Entry, game: GameMap?, played: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            actionRow(entry, game: game, played: played, labels: true)
            // Two rows with labels, before only symbols.
            Grid(alignment: .leading, horizontalSpacing: Theme.s(16), verticalSpacing: Theme.s(6)) {
                if list == .own {
                    GridRow {
                        small(L("Edit"), "pencil", labels: true) { edit(entry.id, entry.map) }
                        small(L("Test game"), "play.fill", labels: true, enabled: game != nil) { onTestGame(entry.map) }
                    }
                    GridRow {
                        small(L("Share"), "square.and.arrow.up", labels: true, enabled: false) {}
                        small(L("Delete"), "trash", labels: true) { deleting = entry }.foregroundStyle(Theme.warning)
                    }
                } else {
                    small(L("Delete"), "trash", labels: true) { deleting = entry }.foregroundStyle(Theme.warning)
                }
            }
            actionRow(entry, game: game, played: played, labels: false)
        }
    }

    private func actionRow(_ entry: CustomMapStore.Entry, game: GameMap?, played: Bool, labels: Bool) -> some View {
        HStack(spacing: Theme.s(labels ? 12 : 22)) {
            if list == .own {
                small(L("Edit"), "pencil", labels: labels) { edit(entry.id, entry.map) }
                small(L("Test game"), "play.fill", labels: labels, enabled: game != nil) { onTestGame(entry.map) }
                // Sharing comes with the next step; until then the button only explains itself.
                small(L("Share"), "square.and.arrow.up", labels: labels, enabled: false) {}
                    .accessibilityHint(played ? L("Sharing comes in a later version") : L("Play a test game first"))
            }
            small(L("Delete"), "trash", labels: labels) { deleting = entry }
                .foregroundStyle(Theme.warning)
        }
    }

    private func small(_ title: String, _ symbol: String, labels: Bool, enabled: Bool = true,
                       action: @escaping () -> Void) -> some View {
        Button(action: action) {
            if labels {
                Label(title, systemImage: symbol).labelStyle(.titleAndIcon).lineLimit(1).fixedSize()
            } else {
                Image(systemName: symbol).font(.system(size: Theme.s(17)))
            }
        }
        .accessibilityLabel(title)
        .font(Theme.mono(13))
        .foregroundStyle(Theme.green)
        .buttonStyle(ClickButtonStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
    }

    // MARK: Copy

    private var copyChooser: some View {
        VStack(spacing: Theme.s(12)) {
            PageHeader(L("Copy of a map"), onBack: { choosingCopy = false })
            Text(L("Pick a map: your copy keeps its path and gets your name and world."))
                .font(Theme.mono(13)).foregroundStyle(.gray)
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: Theme.s(140)), spacing: Theme.s(12))], spacing: Theme.s(12)) {
                    ForEach(GameMap.all, id: \.id) { map in
                        MapCard(map: map, selected: false, size: Theme.s(130))
                            .onTapGesture {
                                choosingCopy = false
                                let name = String(L("Copy of \(L(key: map.name))").prefix(MatchSetup.maxNameLength))
                                // After the sheet has closed: a page cannot open while another one is closing.
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                                    edit(nil, CustomMap(copying: map, name: name))
                                }
                            }
                    }
                }
            }
        }
        .padding(Theme.s(16))
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .pageSizedSheet()
    }
}

/// The map the editor opens with; `mapID` nil for a map that is not saved yet.
struct EditorTarget: Identifiable {
    let id = UUID()
    let mapID: String?
    let map: CustomMap
}
