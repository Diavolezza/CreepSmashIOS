import SwiftUI

/// The host is gone; the devices connect to the new host (a few seconds).
struct HandoverOverlay: View {
    let text: String
    let onBack: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.7).ignoresSafeArea()
            VStack(spacing: Theme.s(14)) {
                ProgressView().tint(Theme.green)
                Text(text).font(Theme.mono(15)).foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center).frame(maxWidth: Theme.s(460))
                Button(L("Back to menu")) { onBack() }.buttonStyle(MenuButtonStyle(color: Theme.text))
            }
        }
    }
}

/// The round cannot go on (connection lost, the other device is too old, …).
struct ConnectionProblemOverlay: View {
    let text: String
    let onBack: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.7).ignoresSafeArea()
            VStack(spacing: Theme.s(14)) {
                Text(L("Connection problem")).font(Theme.pixel(20)).foregroundStyle(Theme.warning)
                Text(text).font(Theme.mono(14)).foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center).frame(maxWidth: Theme.s(460))
                Button(L("Back to menu")) { onBack() }.buttonStyle(MenuButtonStyle(color: Theme.text))
            }
        }
    }
}
