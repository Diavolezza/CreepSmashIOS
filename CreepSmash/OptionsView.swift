import SwiftUI
import CreepSmashCore

/// Options: name, sounds on/off, shot sounds, volume, music.
struct OptionsView: View {
    @Environment(\.soundEffects) private var soundEffects
    @Environment(\.music) private var musicPlayer
    @Environment(GameCenter.self) private var gameCenter
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SoundManager.Key.enabled) private var enabled = true
    @AppStorage(SoundManager.Key.shots) private var shots = true
    @AppStorage(SoundManager.Key.volume) private var volume: Double = 0.7
    @AppStorage(SoundManager.Key.music) private var music = true
    @AppStorage(SoundManager.Key.musicVolume) private var musicVolume: Double = 0.5
    @AppStorage("playerName") private var playerName = ""

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(L("Options")) { dismiss() }
                .padding(.horizontal, Theme.s(20))
                .padding(.vertical, Theme.s(10))
            ScrollViewReader { proxy in
            Form {
                Section(L("Player")) {
                    if let name = gameCenter.playerName {
                        // The symbol in a fixed box, as large as the text and clear of it and of the top.
                        HStack(spacing: Theme.s(14)) {
                            Image(systemName: "gamecontroller.fill")
                                .font(.system(size: Theme.s(17)))
                                .foregroundStyle(Theme.green)
                                .frame(width: Theme.s(30), alignment: .center)
                            Text(verbatim: name).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .padding(.vertical, Theme.s(8))
                        Text(L("Your name comes from Game Center."))
                            .font(.footnote).foregroundStyle(.secondary)
                    } else {
                        TextField(L("Your name"), text: $playerName)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled()
                    }
                }
                Section(L("Sound")) {
                    Toggle(L("Sounds"), isOn: $enabled)
                    Toggle(L("Shot sounds"), isOn: $shots)
                        .disabled(!enabled)
                    HStack {
                        Image(systemName: "speaker.fill").foregroundStyle(.gray)
                        Slider(value: $volume, in: 0...1, onEditingChanged: { editing in
                            if !editing { soundEffects?.play("shoot2", spacing: 0) }
                        })
                        Image(systemName: "speaker.wave.3.fill").foregroundStyle(.gray)
                    }
                    .disabled(!enabled)
                }
                Section(L("Music")) {
                    Toggle(L("Background music"), isOn: $music)
                    HStack {
                        Image(systemName: "music.note").foregroundStyle(.gray)
                        Slider(value: $musicVolume, in: 0...1)
                        Image(systemName: "music.note.list").foregroundStyle(.gray)
                    }
                    .disabled(!music)
                }
                .onChange(of: music) { musicPlayer?.update() }
                .onChange(of: musicVolume) { musicPlayer?.update() }
                Section {
                    Text(L("In silent mode the game stays quiet."))
                        .font(Theme.mono(15))
                        .foregroundStyle(.gray)
                }
                if NetLog.enabled, let url = NetLog.url {
                    Section(L("Test version")) {
                        ShareLink(item: url, subject: Text("CreepSmash log"),
                                  message: Text(L("Network log of CreepSmash"))) {
                            Label(L("Send log"), systemImage: "square.and.arrow.up")
                        }
                        Text(L("Records the connection during online games and your moves in games against the computer. Please send it after a test round."))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                OtherAppsSection().id("otherApps")
            }
            .font(Theme.mono(15))
            .scrollContentBackground(.hidden)
            .onAppear {
                // Screenshots: "-optionsBottom" scrolls down to the other apps.
                if ProcessInfo.processInfo.arguments.contains("-optionsBottom") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { proxy.scrollTo(OtherApp.available.last?.id ?? "otherApps", anchor: .bottom) }
                }
            }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .pageSizedSheet()
    }
}
