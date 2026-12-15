import SwiftUI
import UIKit
import CreepSmashCore
import CreepSmashMapArt

/// Sharing own maps as files (`<name>.creepmap`) and receiving them (AirDrop, Messages, Mail, Files).
/// Only with `Features.customMaps`; where it is off (App Store builds) opened files are ignored.
enum MapSharing {
    /// Opens the system share sheet with the map as a file.
    @MainActor static func share(_ map: CustomMap) {
        guard Features.customMaps, let top = topController() else { return }
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("SharedMaps", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let file = folder.appendingPathComponent(MapFile.fileName(for: map))
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try MapFile.data(for: map).write(to: file, options: .atomic)
        } catch {
            NSLog("map sharing: writing \(file.lastPathComponent) failed: \(error)")
            return
        }
        let sheet = UIActivityViewController(activityItems: [file], applicationActivities: nil)
        sheet.completionWithItemsHandler = { _, _, _, _ in try? FileManager.default.removeItem(at: folder) }
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = top.view
            popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        top.present(sheet, animated: true)
    }

    /// The controller on top of everything shown (a page or sheet), to present from.
    @MainActor static func topController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive && $0.keyWindow != nil }
            ?? scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var top = scene?.keyWindow?.rootViewController ?? scene?.windows.first?.rootViewController
        while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
        return top
    }
}

/// Received map files: checked at once, shown as "Map received" as soon as no game is running.
@MainActor @Observable
final class MapInbox {
    static let shared = MapInbox()

    /// The button clicks of the page that shows a received map (it is presented outside the root view).
    @ObservationIgnored var soundEffects: SoundManager?

    enum Received {
        case map(CustomMap)
        /// The same map (same content) is in a list already.
        case already(CustomMap, CustomMapStore.List)
        case failed(MapFile.Failure)
    }

    /// Set by the root view: while a game runs, a received map waits for the menu.
    var gameRunning = false {
        didSet { if !gameRunning { showWhenPossible() } }
    }
    /// Counts the maps taken over (the workshop reloads its lists).
    private(set) var taken = 0
    private var pending: Received?
    private weak var shown: UIViewController?

    /// A file opened with the app (onOpenURL).
    func open(_ url: URL) {
        guard Features.customMaps, url.isFileURL else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        let result = MapFile.read(contentsOf: url)
        if scoped { url.stopAccessingSecurityScopedResource() }
        // Files copied for the app (Documents/Inbox) are not needed any more.
        if url.pathComponents.contains("Inbox") { try? FileManager.default.removeItem(at: url) }
        switch result {
        case .success(let map):
            if let list = CustomMapLibrary.store.list(containing: map.id) {
                pending = .already(map, list)
            } else {
                pending = .map(map)
            }
        case .failure(let failure):
            NSLog("map inbox: \(url.lastPathComponent) refused: \(failure)")
            pending = .failed(failure)
        }
        showWhenPossible()
    }

    private func showWhenPossible() {
        guard pending != nil, !gameRunning else { return }
        // After pages that are just opening or closing (back from a game, the app coming to the front).
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [self] in
            guard let received = pending, !gameRunning, shown == nil, let top = MapSharing.topController() else { return }
            pending = nil
            let page = UIHostingController(rootView:
                ReceivedMapView(received: received, onTake: { [weak self] map in self?.take(map) },
                                onClose: { [weak self] in self?.close() })
                    .environment(\.locale, AppLanguage.current.locale)
                    .environment(\.soundEffects, soundEffects)
                    .preferredColorScheme(.dark)
                    .tint(Theme.green))
            page.overrideUserInterfaceStyle = .dark
            page.modalPresentationStyle = .pageSheet
            page.isModalInPresentation = true
            shown = page
            top.present(page, animated: true)
        }
    }

    private func take(_ map: CustomMap) {
        do {
            try CustomMapLibrary.store.save(map, to: .friends)
            taken += 1
        } catch {
            NSLog("map inbox: saving \(map.id) failed: \(error)")
        }
        close()
    }

    private func close() {
        shown?.dismiss(animated: true)
        shown = nil
        showWhenPossible()
    }
}

/// "Map received": picture, name, length, world, tempo and the result of the check; take it over or
/// refuse it. Also the message for a map that is there already or a file that is no map.
struct ReceivedMapView: View {
    let received: MapInbox.Received
    let onTake: (CustomMap) -> Void
    let onClose: () -> Void

    var body: some View {
        // Below each other where there is room (iPad), side by side otherwise (iPhone in landscape).
        GeometryReader { geo in
            Group {
                if geo.size.height >= geo.size.width * 0.9 {
                    VStack(spacing: Theme.s(14)) {
                        title
                        picture(size: min(Theme.s(260), geo.size.width * 0.6))
                        details
                    }
                } else {
                    HStack(spacing: Theme.s(20)) {
                        picture(size: min(Theme.s(220), geo.size.height * 0.8))
                        VStack(spacing: Theme.s(12)) {
                            title
                            details
                        }
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .padding(Theme.s(24))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
    }

    private var map: CustomMap? {
        switch received {
        case .map(let map), .already(let map, _): map
        case .failed: nil
        }
    }

    private var title: some View {
        Text(map == nil ? L("Not a usable map") : L("Map received"))
            .font(Theme.pixel(map == nil ? 16 : 18))
            .foregroundStyle(map == nil ? Theme.warning : Theme.green)
            .multilineTextAlignment(.center)
    }

    @ViewBuilder private func picture(size: CGFloat) -> some View {
        if let map {
            Group {
                if let image = CustomMapLibrary.draftImage(map, size: MapRenderer.thumbnailSize) {
                    Image(uiImage: image).resizable()
                } else {
                    Color.gray.opacity(0.2)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: Theme.s(8)))
            .overlay(RoundedRectangle(cornerRadius: Theme.s(8)).stroke(Color.gray.opacity(0.4), lineWidth: 1))
        }
    }

    @ViewBuilder private var details: some View {
        switch received {
        case .map(let map):
            info(map)
            Label(L("Checked: it keeps all the rules"), systemImage: "checkmark.seal.fill")
                .font(Theme.mono(14)).foregroundStyle(Theme.green)
            Text(L("Take it over and you find it in the map workshop under “From friends”, to play against the computer."))
                .font(Theme.mono(12)).foregroundStyle(.gray)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: Theme.s(420))
            HStack(spacing: Theme.s(14)) {
                Button(L("Refuse")) { onClose() }
                    .buttonStyle(MenuButtonStyle(color: Theme.text, minWidth: Theme.s(150), shrinks: false))
                Button(L("Take over")) { onTake(map) }
                    .buttonStyle(MenuButtonStyle(minWidth: Theme.s(150), shrinks: false))
            }
        case .already(let map, let list):
            info(map)
            Text(list == .own ? L("You have this map already, under “My maps”.")
                              : L("You have this map already, under “From friends”."))
                .font(Theme.mono(14)).foregroundStyle(Theme.text).multilineTextAlignment(.center)
            Button(L("OK")) { onClose() }
                .buttonStyle(MenuButtonStyle(minWidth: Theme.s(150), shrinks: false))
        case .failed(let failure):
            Text(message(failure)).font(Theme.mono(14)).foregroundStyle(Theme.text)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: Theme.s(420))
            Button(L("OK")) { onClose() }
                .buttonStyle(MenuButtonStyle(minWidth: Theme.s(150), shrinks: false))
        }
    }

    private func info(_ map: CustomMap) -> some View {
        let game = try? map.gameMap()
        return VStack(spacing: Theme.s(6)) {
            Text(verbatim: map.name).font(Theme.mono(18, .bold)).foregroundStyle(Theme.text)
            Text(verbatim: [L("Length \(map.cellLength)"), map.world.label]
                .joined(separator: " · "))
                .font(Theme.mono(13)).foregroundStyle(.gray).multilineTextAlignment(.center)
            if let game {
                Text(CustomMapLibrary.tempo(of: game).caption).font(Theme.mono(13)).foregroundStyle(Theme.gold)
            }
        }
    }

    private func message(_ failure: MapFile.Failure) -> String {
        switch failure {
        case .tooLarge: L("The file is too large for a CreepSmash map.")
        case .notAMap: L("This file is not a CreepSmash map.")
        case .newerFormat: L("This map was made with a newer version of CreepSmash. Update the app to open it.")
        case .invalid: L("The map is damaged or breaks the rules, so it cannot be played.")
        case .unreadable: L("The file could not be read.")
        }
    }
}
