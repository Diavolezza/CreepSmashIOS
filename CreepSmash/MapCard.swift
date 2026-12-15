import SwiftUI
import CreepSmashCore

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
                // One line under the name, the tempo; no feature tags (jumps, fast lanes …): the picture shows them.
                Text(CustomMapLibrary.tempo(of: map).caption)
                    .font(Theme.mono(10))
                    .foregroundStyle(.gray)
            }
        }
        .contentShape(Rectangle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
