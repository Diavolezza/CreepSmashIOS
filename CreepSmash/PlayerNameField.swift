import SwiftUI
import CreepSmashCore

/// The player's name: the Game Center name while signed in, otherwise the one typed into the app.
enum PlayerName {
    @MainActor static func current(typed: String) -> String {
        GameCenter.shared.playerName ?? typed.trimmingCharacters(in: .whitespaces)
    }
}

/// Where the player's name is set: a text field, or – signed in to Game Center – that name, not editable.
struct PlayerNameField: View {
    @Binding var text: String
    var width: CGFloat? = nil

    var body: some View {
        if let name = GameCenter.shared.playerName {
            HStack(spacing: Theme.s(6)) {
                Image(systemName: "gamecontroller.fill").foregroundStyle(Theme.green)
                Text(verbatim: name).foregroundStyle(Theme.text).lineLimit(1)
            }
            .font(Theme.mono(14))
            .frame(width: width, alignment: .leading)
            .accessibilityLabel(L("Name from Game Center: \(name)"))
        } else {
            TextField(L("Your name"), text: $text)
                .textFieldStyle(.roundedBorder)
                .font(Theme.mono(14))
                .frame(width: width)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
        }
    }
}
