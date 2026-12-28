import SwiftUI
import UIKit
import CreepSmashCore

struct GameScreen: View {
    @Bindable var controller: GameController
    let onRestart: () -> Void
    let onExit: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @Environment(ProgressStore.self) private var records
    @State private var showOptions = false
    @State private var showReport = false
    @State private var showRecords = false
    /// Online in the background: iOS lets the app run on for about half a minute, so the connections survive
    /// a short app switch (otherwise the system suspends the app at once and the connections drop).
    @State private var backgroundTask: UIBackgroundTaskIdentifier = .invalid

    var body: some View {
        GeometryReader { geo in
            // The arrangement depends on the shape of the window: iPhone landscape – controls left and right
            // of the boards; iPad landscape – controls below the boards; a window taller than wide (possible
            // with iPad window resizing) – the boards on top of each other, the controls to their right.
            let ratio = geo.size.height / geo.size.width
            if ratio < 0.6 {
                WideLayout(controller: controller, size: geo.size)
            } else if ratio < 1.05 {
                if controller.isGroup { GroupTallLayout(controller: controller, size: geo.size) } else { TallLayout(controller: controller, size: geo.size) }
            } else {
                if controller.isGroup { GroupStackedLayout(controller: controller, size: geo.size) } else { StackedLayout(controller: controller, size: geo.size) }
            }
        }
        .padding(.horizontal, Theme.s(4))
        .background(Theme.background.ignoresSafeArea())
        // Tooltip of the tower or creep button under the pointer, above everything else.
        .overlayPreferenceValue(HoverTipKey.self) { tip in
            if let tip { HoverTipBubble(tip: tip) }
        }
        .overlay {
            if controller.isPaused, !isFinished, controller.connectionProblem == nil {
                PauseOverlay(controller: controller, onOptions: { showOptions = true }, onExit: onExit)
            }
        }
        .overlay {
            // Watching: no result panel until the game is over for everybody.
            if case let .finished(rank) = controller.hud.phase, !(controller.spectating && !controller.hud.isGameOver) {
                if controller.testMap != nil {
                    let result = GameResult(rank: rank, isOver: controller.hud.isGameOver, winner: controller.game.winner)
                    TestFinishedOverlay(controller: controller, won: result == .won, onExit: onExit)
                } else {
                    FinishedOverlay(controller: controller, rank: rank, onRestart: onRestart,
                                    onReport: { showReport = true }, onRecords: { showRecords = true }, onExit: onExit)
                }
            }
        }
        .overlay(alignment: .bottom) {
            if controller.spectating && !controller.hud.isGameOver { SpectatorBar(controller: controller) }
        }
        .overlay { if let problem = controller.connectionProblem { ConnectionProblemOverlay(text: problem, onBack: exit) } }
        .overlay {
            if let note = controller.handoverNote, controller.connectionProblem == nil { HandoverOverlay(text: note, onBack: exit) }
        }
        .pageSheet(isPresented: $showOptions) { OptionsView() }
        // Records and evaluation fill the screen: over the game behind them they were hard to read.
        .pageCover(isPresented: $showRecords) { HallOfFameView(tab: .statistics, lastMode: records.record.lastGame?.mode) }
        .pageCover(isPresented: $showReport) {
            if let summary = controller.summary {
                GameReportView(summary: summary, myName: controller.hud.myName)
            }
        }
        .onAppear { controller.screenAppeared() }
        .onDisappear { controller.screenDisappeared(); endBackgroundTask() }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                controller.keepRunning()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            NetLog.log("scene \(phase)")
            // Online only in the background: a brief "inactive" (notification, Control Center, Game Center
            // banner) must not stop the others' game.
            let away = controller.isOnline ? phase == .background : phase != .active
            if away, !isFinished { controller.setPaused(true) }
            if controller.isOnline, phase == .background, backgroundTask == .invalid, !isFinished {
                backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "online round") {
                    NetLog.log("background time is up")
                    endBackgroundTask()
                }
                NetLog.log("background task started")
            }
            if phase == .active { endBackgroundTask() }
            // Tests in the Simulator: "-resumeOnReturn S" goes on S seconds after coming back to the front.
            if phase == .active, let i = ProcessInfo.processInfo.arguments.firstIndex(of: "-resumeOnReturn"),
               i + 1 < ProcessInfo.processInfo.arguments.count, let delay = Double(ProcessInfo.processInfo.arguments[i + 1]) {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { controller.setPaused(false) }
            }
        }
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    private var isFinished: Bool {
        if case .finished = controller.hud.phase { return true }
        return false
    }

    /// Back to the menu after the end, or when the round cannot go on.
    private func exit() {
        controller.leave()
        onExit()
    }
}
