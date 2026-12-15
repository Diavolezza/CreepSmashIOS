import SwiftUI

/// Tooltip of a button under the pointer (Mac, iPad with mouse or trackpad). It appears after a
/// short pause and is drawn by the game screen above everything else (see `HoverTipBubble`).
struct HoverTip {
    let text: String
    let anchor: Anchor<CGRect>
}

struct HoverTipKey: PreferenceKey {
    static let defaultValue: HoverTip? = nil
    static func reduce(value: inout HoverTip?, nextValue: () -> HoverTip?) { value = value ?? nextValue() }
}

private struct HoverTipModifier: ViewModifier {
    let text: String
    @State private var hovering = false
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .onHover { inside in
                hovering = inside
                guard inside else { shown = false; return }
                Task {
                    try? await Task.sleep(for: .milliseconds(350))
                    if hovering { shown = true }
                }
            }
            .anchorPreference(key: HoverTipKey.self, value: .bounds) { shown ? HoverTip(text: text, anchor: $0) : nil }
            .onAppear {
                // Launch argument "-tip <start of the text>" shows that tooltip (screenshots).
                let args = ProcessInfo.processInfo.arguments
                if let i = args.firstIndex(of: "-tip"), i + 1 < args.count, text.hasPrefix(args[i + 1]) { shown = true }
            }
    }
}

extension View {
    func hoverTip(_ text: String) -> some View { modifier(HoverTipModifier(text: text)) }
}

/// The tooltip box below its button (above it near the bottom edge), aligned to the side of the button
/// that faces the screen edge – so it covers the buttons after this one, not the cheaper ones before it.
struct HoverTipBubble: View {
    let tip: HoverTip

    var body: some View {
        GeometryReader { geo in
            let r = geo[tip.anchor]
            let gap = Theme.s(6)
            let width = Theme.s(200)
            let x = min(max(0, r.midX < geo.size.width / 2 ? r.minX : r.maxX - width), geo.size.width - width)
            ZStack(alignment: .topLeading) {
                if r.maxY > geo.size.height * 0.82 {
                    // Near the bottom edge: above the button.
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        bubble
                    }
                    .frame(width: width, height: max(0, r.minY - gap))
                    .offset(x: x)
                } else {
                    bubble.offset(x: x, y: r.maxY + gap)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .allowsHitTesting(false)
    }

    private var bubble: some View {
        Text(tip.text)
            .font(Theme.mono(10))
            .foregroundStyle(Theme.text)
            .frame(width: Theme.s(190), alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(Theme.s(5))
            .frame(width: Theme.s(200))
            .background(RoundedRectangle(cornerRadius: Theme.s(6)).fill(Color.black.opacity(0.94)))
            .overlay(RoundedRectangle(cornerRadius: Theme.s(6)).stroke(Theme.dimGreen, lineWidth: Theme.s(1)))
    }
}
