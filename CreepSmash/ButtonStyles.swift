import SwiftUI

/// The big arcade button of menus and panels: pixel font, colored frame and a hard shadow.
struct MenuButtonStyle: ButtonStyle {
    var color: Color = Theme.green
    var minWidth: CGFloat = 220
    /// Use the full available width.
    var fill = false
    /// Let long labels shrink to fit; off where all buttons should show the same font size.
    var shrinks = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.pixel(13))
            .textCase(.uppercase)
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(shrinks ? 0.7 : 1)
            .fixedSize(horizontal: !shrinks, vertical: false)
            .padding(.horizontal, Theme.s(14))
            .frame(minWidth: minWidth, maxWidth: fill ? .infinity : nil)
            .padding(.vertical, Theme.s(12))
            .background(RoundedRectangle(cornerRadius: Theme.s(6)).fill(Color.black))
            .overlay(RoundedRectangle(cornerRadius: Theme.s(6)).stroke(color, lineWidth: Theme.s(2)))
            // Arcade look: hard shadow offset to the bottom right, pressed = shifted into it.
            .background(RoundedRectangle(cornerRadius: Theme.s(6)).fill(color.opacity(0.35)).offset(x: Theme.s(4), y: Theme.s(4)))
            .offset(x: configuration.isPressed ? Theme.s(3) : 0, y: configuration.isPressed ? Theme.s(3) : 0)
            .modifier(ClickWhenPressed(isPressed: configuration.isPressed))
    }
}

/// A button without its own look (like `.plain`) that ticks when pressed: for the buttons of the menus.
struct ClickButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
            .modifier(ClickWhenPressed(isPressed: configuration.isPressed))
    }
}

/// Ticks when the button goes down (the sounds come from the environment, see `AppServices`).
private struct ClickWhenPressed: ViewModifier {
    let isPressed: Bool
    @Environment(\.soundEffects) private var soundEffects

    func body(content: Content) -> some View {
        content.onChange(of: isPressed) { _, pressed in
            if pressed { soundEffects?.click() }
        }
    }
}
