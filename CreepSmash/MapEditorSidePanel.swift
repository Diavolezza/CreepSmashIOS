import SwiftUI
import CreepSmashCore

/// Right of the board in the map editor: world, obstacles, tower values, the rules with their state and
/// the test game.
struct MapEditorSidePanel: View {
    let world: CustomMap.World
    @Binding var tool: MapEditor.Tool
    @Binding var slot: Int
    @Binding var showTowerValues: Bool
    let info: MapEditorView.Info
    let onWorld: (CustomMap.World) -> Void
    let onTestGame: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.s(12)) {
            section(L("World"))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: Theme.s(86)), spacing: Theme.s(6))], spacing: Theme.s(6)) {
                ForEach(CustomMap.World.allCases, id: \.self) { world in
                    chip(world.label, selected: self.world == world) { onWorld(world) }
                }
            }
            section(L("Obstacles"))
            HStack(spacing: Theme.s(6)) {
                ForEach(Array(CustomMap.slots), id: \.self) { s in
                    Button {
                        slot = s
                        tool = .obstacle
                    } label: {
                        VStack(spacing: Theme.s(2)) {
                            Image(uiImage: ObstacleIcons.image(world, slot: s))
                                .resizable().frame(width: Theme.s(40), height: Theme.s(40))
                            Text(world.objectLabel(slot: s)).font(Theme.mono(10)).lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(Theme.s(3))
                        .foregroundStyle(Theme.text)
                        .background(RoundedRectangle(cornerRadius: Theme.s(5)).fill(Theme.panel))
                        .overlay(RoundedRectangle(cornerRadius: Theme.s(5))
                            .stroke(tool == .obstacle && slot == s ? Theme.green : Color.gray.opacity(0.3),
                                    lineWidth: tool == .obstacle && slot == s ? 2 : 1))
                    }
                    .buttonStyle(ClickButtonStyle())
                }
            }
            Toggle(isOn: $showTowerValues) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("Tower value")).font(Theme.mono(14)).foregroundStyle(Theme.text)
                    Text(L("How much of the path a tower there reaches")).font(Theme.mono(11)).foregroundStyle(.gray)
                }
            }
            .tint(Theme.green)
            section(L("Rules"))
            VStack(alignment: .leading, spacing: Theme.s(3)) {
                // Size and coordinates are checked too, but no drawing in the editor can break them.
                ForEach(info.results.filter { $0.passed == false || ($0.rule != .size && $0.rule != .coordinates) },
                        id: \.rule) { result in
                    HStack(alignment: .firstTextBaseline, spacing: Theme.s(6)) {
                        Circle().fill(result.passed ? Theme.green : Theme.warning)
                            .frame(width: Theme.s(8), height: Theme.s(8))
                        Text(result.rule.label(result)).font(Theme.mono(12))
                            .foregroundStyle(result.passed ? Theme.text : Theme.warning)
                    }
                }
            }
            Text(infoLine).font(Theme.mono(12)).foregroundStyle(Theme.gold)
            Button(L("Test game")) { onTestGame() }
            .buttonStyle(MenuButtonStyle(minWidth: 0, fill: true, shrinks: true))
            .disabled(!info.isValid)
            .opacity(info.isValid ? 1 : 0.45)
            if !info.isValid {
                Text(L("A test game can start once every rule is green.")).font(Theme.mono(11)).foregroundStyle(.gray)
            }
        }
        .padding(.bottom, Theme.s(8))
    }

    private var infoLine: String {
        var parts = [L("Length \(info.length)")]
        if let tempo = info.tempo { parts.append(tempo.caption) }
        return parts.joined(separator: " · ")
    }

    private func section(_ title: String) -> some View {
        Text(title).font(Theme.pixel(10)).foregroundStyle(Theme.green)
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(Theme.mono(13)).lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Theme.s(5))
                .foregroundStyle(selected ? Color.black : Theme.text)
                .background(RoundedRectangle(cornerRadius: Theme.s(5)).fill(selected ? Theme.green : Theme.panel))
        }
        .buttonStyle(ClickButtonStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
