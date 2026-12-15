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
                // Own maps have long names (up to 24 characters): one line, a little smaller, never much
                // wider than the picture, so the cards of a row keep their spacing.
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .truncationMode(.tail)
                .frame(maxWidth: size + Theme.s(16))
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
