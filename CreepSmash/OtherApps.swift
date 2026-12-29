import SwiftUI

/// Other apps of the same developer, mentioned unobtrusively at the bottom of the options (as in Puzzleknecht).
struct OtherApp: Identifiable {
    let id: String
    let name: String
    /// English key of the one-line description (German in the string catalog).
    let subtitle: String
    /// Image set in the asset catalog.
    let icon: String
    /// App Store ID (the number after "id"); without one the app is not shown (not released yet).
    let appStoreID: String?
    /// Project page of an app that is not in the App Store.
    var page: String?

    var url: URL? {
        if let appStoreID { return URL(string: "https://apps.apple.com/app/id\(appStoreID)") }
        if let page { return URL(string: page) }
        // Screenshots: "-allOtherApps" also shows the apps not released yet.
        return ProcessInfo.processInfo.arguments.contains("-allOtherApps") ? URL(string: "https://apps.apple.com") : nil
    }

    static let all: [OtherApp] = [
        OtherApp(id: "wortuhr", name: "Wortuhr", subtitle: "The time in words, for iPhone, iPad and Mac",
                 icon: "AppWortuhr", appStoreID: "6826591590"),
        OtherApp(id: "puzzleknecht", name: "Puzzleknecht", subtitle: "Jigsaw puzzles: where does this piece go?",
                 icon: "AppPuzzleknecht", appStoreID: "6840569304"),
        OtherApp(id: "appmeister", name: "Appmeister", subtitle: "Updates for all the apps on your Mac",
                 icon: "AppAppmeister", appStoreID: nil, page: "https://github.com/Diavolezza/Appmeister"),
    ]

    static var available: [OtherApp] { all.filter { $0.url != nil } }
}

/// The section at the bottom of the options: icon, name, one line, a small arrow; a tap opens the App Store or the project page.
struct OtherAppsSection: View {
    var body: some View {
        if !OtherApp.available.isEmpty {
            Section(L("More apps by the same developer")) {
                ForEach(OtherApp.available) { app in
                    if let url = app.url {
                        Link(destination: url) {
                            HStack(spacing: 14) {
                                Image(app.icon)
                                    .resizable()
                                    .frame(width: 44, height: 44)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: app.name).foregroundStyle(Theme.text)
                                    Text(L(key: app.subtitle)).font(Theme.mono(13)).foregroundStyle(.gray)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "arrow.up.right")
                                    .font(.footnote)
                                    .foregroundStyle(.gray)
                                    .accessibilityHidden(true)
                            }
                        }
                        .accessibilityHint(Text(app.page == nil ? L("Opens the App Store") : L("Opens the project page")))
                        .id(app.id)
                    }
                }
            }
        }
    }
}
