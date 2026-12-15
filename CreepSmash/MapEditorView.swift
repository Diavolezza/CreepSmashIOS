import SwiftUI
import UIKit
import CreepSmashCore
import CreepSmashMapArt

/// The map editor of the workshop: tools on the left, the board in the middle, world, obstacles, rules
/// and information on the right. Drawn with `MapRenderer`, so the board looks as it will in the game.
struct MapEditorView: View {
    @Environment(WorkshopRoute.self) private var workshopRoute
    @Environment(\.dismiss) private var dismiss
    /// Starts a test game on the saved map.
    let onTestGame: (CustomMap) -> Void

    @State private var editor: MapEditor
    /// Id of the saved version (nil: never saved).
    @State private var savedID: String?
    /// Canonical text of the saved version, to tell whether there are changes.
    @State private var savedText: String?
    @State private var name: String
    @State private var tool: MapEditor.Tool = .path
    @State private var slot = 1
    @State private var factor = 2
    @State private var showTowerValues = false
    @State private var picture: UIImage?
    @State private var renderTask: Task<Void, Never>?
    /// Information shown below the rules, updated when the finger lifts (never while drawing).
    @State private var info = Info()
    @State private var finger: CGPoint?
    @State private var lastFinger: CGPoint?
    @State private var lastCell: GridPoint?
    /// The finger's way in this stroke (recent points), for its direction.
    @State private var trail: [CGPoint] = []
    @State private var confirmDiscard = false
    @State private var saveFailed = false
    /// The hint for the chosen tool, shown above the board for a few seconds after choosing it.
    @State private var hintShown = true
    @State private var hintTask: Task<Void, Never>?
    private let haptics = UISelectionFeedbackGenerator()

    struct Info: Equatable {
        var length = 0
        var tempo: MapTempo?
        var results: [CustomMap.RuleResult] = []
        var towerValues: [GridPoint: Int] = [:]
        var isValid = false
    }

    init(id: String?, map: CustomMap, onTestGame: @escaping (CustomMap) -> Void) {
        self.onTestGame = onTestGame
        _editor = State(initialValue: MapEditor(map: map))
        _savedID = State(initialValue: id)
        _savedText = State(initialValue: id == nil ? nil : map.canonicalText)
        _name = State(initialValue: map.name)
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-towerValues") { _showTowerValues = State(initialValue: true) }
        #endif
    }

    private var hasChanges: Bool { editor.map.canonicalText != savedText }
    private var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    var body: some View {
        GeometryReader { geo in
            let landscape = geo.size.width > geo.size.height
            VStack(spacing: Theme.s(8)) {
                topBar
                if landscape {
                    HStack(alignment: .top, spacing: Theme.s(12)) {
                        tools(vertical: true)
                        boardArea
                        ScrollView { sidePanel }.frame(width: min(Theme.s(300), geo.size.width * 0.3))
                    }
                } else {
                    tools(vertical: false)
                    boardArea
                    ScrollView { sidePanel }
                }
            }
            .padding(.horizontal, Theme.s(14))
            .padding(.vertical, Theme.s(8))
        }
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onAppear {
            refresh()
            render()
            showHint()
        }
        .onChange(of: tool) { showHint() }
        .onChange(of: factor) { showHint() }
        .onChange(of: editor.map) { render() }
        .confirmationDialog(L("Discard your changes?"), isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button(L("Discard"), role: .destructive) { withoutSliding { dismiss() } }
            Button(L("Save"), action: { if save() { withoutSliding { dismiss() } } })
            Button(L("Cancel"), role: .cancel) {}
        }
        .alert(L("The map could not be saved."), isPresented: $saveFailed) { Button("OK") {} }
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: Theme.s(12)) {
            Button {
                if hasChanges && !(savedID == nil && editor.map.path.isEmpty && editor.map.allBlocked.isEmpty) {
                    confirmDiscard = true
                } else {
                    withoutSliding { dismiss() }
                }
            } label: {
                HStack(spacing: Theme.s(4)) {
                    Image(systemName: "chevron.left").font(.system(size: Theme.s(13), weight: .bold))
                    Text(L("Back")).font(Theme.mono(14, .semibold))
                }
                .foregroundStyle(Theme.text)
            }
            .buttonStyle(ClickButtonStyle())
            .keyboardShortcut(.cancelAction)
            HStack(spacing: Theme.s(6)) {
                TextField(L("Map name"), text: $name)
                    .textFieldStyle(.roundedBorder)
                    .font(Theme.mono(15))
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onChange(of: name) { _, value in
                        let limited = String(value.prefix(MatchSetup.maxNameLength))
                        if limited != value { name = limited }
                        editor.setName(limited)
                        refresh()
                    }
                Text(verbatim: "\(name.count)/\(MatchSetup.maxNameLength)")
                    .font(Theme.mono(12))
                    .foregroundStyle(name.trimmingCharacters(in: .whitespaces).isEmpty ? Theme.warning : .gray)
            }
            .frame(maxWidth: Theme.s(360))
            Spacer(minLength: 0)
            iconButton("arrow.uturn.backward", L("Undo")) { editor.undo(); refresh() }
                .disabled(!editor.canUndo)
                .keyboardShortcut("z", modifiers: .command)
            iconButton("arrow.uturn.forward", L("Redo")) { editor.redo(); refresh() }
                .disabled(!editor.canRedo)
                .keyboardShortcut("z", modifiers: [.command, .shift])
            // Saving ends the editing: back to the list, which shows the saved map.
            Button(L("Save")) { if save() { withoutSliding { dismiss() } } }
                .buttonStyle(MenuButtonStyle(minWidth: 0, shrinks: false))
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || !hasChanges)
                .opacity(name.trimmingCharacters(in: .whitespaces).isEmpty || !hasChanges ? 0.45 : 1)
        }
    }

    private func iconButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: Theme.s(17), weight: .bold))
                .frame(width: Theme.s(34), height: Theme.s(34))
                .background(RoundedRectangle(cornerRadius: Theme.s(6)).stroke(Theme.dimGreen, lineWidth: Theme.s(1.5)))
        }
        .foregroundStyle(Theme.green)
        .buttonStyle(ClickButtonStyle())
        .accessibilityLabel(label)
    }

    /// Saves the map in the own maps (replacing its earlier version). Drafts may be saved too.
    @discardableResult
    private func save() -> Bool {
        do {
            let id = try CustomMapLibrary.store.replace(savedID, with: editor.map)
            savedID = id
            savedText = editor.map.canonicalText
            workshopRoute.lastSaved = id
            return true
        } catch {
            saveFailed = true
            return false
        }
    }

    // MARK: Tools

    private func tools(vertical: Bool) -> some View {
        let width = Theme.s(isPhone ? 64 : 76)
        let layout = vertical ? AnyLayout(VStackLayout(spacing: Theme.s(8))) : AnyLayout(HStackLayout(spacing: Theme.s(8)))
        let column = layout {
            ForEach(MapEditor.Tool.allCases, id: \.self) { item in
                Button { tool = item } label: {
                    VStack(spacing: Theme.s(2)) {
                        Image(systemName: item.symbol).font(.system(size: Theme.s(18), weight: .semibold))
                        // with some air on both sides, so the longest label ("Schnellspur") stays inside the button
                        Text(item.label).font(Theme.mono(11)).lineLimit(1).minimumScaleFactor(0.5)
                            .frame(maxWidth: width - Theme.s(10))
                    }
                    .frame(width: width, height: Theme.s(isPhone ? 44 : 54))
                    .foregroundStyle(tool == item ? Color.black : Theme.green)
                    .background(RoundedRectangle(cornerRadius: Theme.s(6)).fill(tool == item ? Theme.green : Color.black))
                    .overlay(RoundedRectangle(cornerRadius: Theme.s(6)).stroke(Theme.dimGreen, lineWidth: Theme.s(1.5)))
                }
                .buttonStyle(ClickButtonStyle())
                .accessibilityAddTraits(tool == item ? .isSelected : [])
                if item == .fastLane && tool == .fastLane {
                    // Factor for the next tap on a straight run, right below its tool: ×1 makes it normal again.
                    Grid(horizontalSpacing: Theme.s(4), verticalSpacing: Theme.s(4)) {
                        if vertical {
                            GridRow { factorButton(1, width: (width - Theme.s(4)) / 2); factorButton(2, width: (width - Theme.s(4)) / 2) }
                            GridRow { factorButton(3, width: (width - Theme.s(4)) / 2); factorButton(4, width: (width - Theme.s(4)) / 2) }
                        } else {
                            GridRow { ForEach(1...4, id: \.self) { factorButton($0, width: Theme.s(34)) } }
                        }
                    }
                }
            }
        }
        // Scrolls where the screen is too small for the column.
        return ScrollView(vertical ? .vertical : .horizontal, showsIndicators: false) { column }
            .scrollBounceBehavior(.basedOnSize)
            .frame(width: vertical ? width + Theme.s(4) : nil)
    }

    private func factorButton(_ f: Int, width: CGFloat) -> some View {
        Button { factor = f } label: {
            Text(verbatim: "×\(f)").font(Theme.mono(14, .bold))
                .frame(width: width, height: Theme.s(26))
                .foregroundStyle(factor == f ? Color.black : Theme.gold)
                .background(RoundedRectangle(cornerRadius: Theme.s(4)).fill(factor == f ? Theme.gold : Color.black))
                .overlay(RoundedRectangle(cornerRadius: Theme.s(4)).stroke(Theme.gold.opacity(0.6), lineWidth: 1))
        }
        .buttonStyle(ClickButtonStyle())
        .accessibilityLabel(f == 1 ? L("Normal lane") : "×\(f)")
    }

    // MARK: Board

    private var boardArea: some View {
        VStack(spacing: Theme.s(4)) {
            // Above the board, never over it; its line keeps its height, so the board does not move.
            hint
            GeometryReader { geo in
                let side = min(geo.size.width, geo.size.height)
                board(side: side)
                    .frame(width: side, height: side)
                    .contentShape(Rectangle())
                    .gesture(drawing(side: side))
                    .overlay { if isPhone, let finger { loupe(at: finger, side: side) } }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func showHint() {
        hintTask?.cancel()
        withAnimation(.easeOut(duration: 0.15)) { hintShown = true }
        hintTask = Task {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.6)) { hintShown = false }
        }
    }

    private func board(side: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            if let picture {
                Image(uiImage: picture).resizable().interpolation(.high)
            } else {
                Color(white: 0.12)
            }
            Canvas { ctx, size in drawMarks(&ctx, size) }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: Theme.s(4)))
        .overlay(RoundedRectangle(cornerRadius: Theme.s(4)).stroke(Theme.dimGreen, lineWidth: 1))
    }

    /// Marks over the drawn map: grid, tower values, start cells, the end of the path, the finger.
    private func drawMarks(_ ctx: inout GraphicsContext, _ size: CGSize) {
        let cell = size.width / CGFloat(Board.cells)
        func rect(_ c: GridPoint) -> CGRect { CGRect(x: CGFloat(c.x) * cell, y: CGFloat(c.y) * cell, width: cell, height: cell) }
        var grid = Path()
        for i in 1..<Board.cells {
            let v = CGFloat(i) * cell
            grid.move(to: CGPoint(x: v, y: 0)); grid.addLine(to: CGPoint(x: v, y: size.height))
            grid.move(to: CGPoint(x: 0, y: v)); grid.addLine(to: CGPoint(x: size.width, y: v))
        }
        ctx.stroke(grid, with: .color(.white.opacity(0.08)), lineWidth: 0.5)
        if showTowerValues, let best = info.towerValues.values.max(), best > 0 {
            for (c, value) in info.towerValues {
                let share = Double(value) / Double(best)
                let color = share > 0.66 ? Theme.green : (share > 0.33 ? Theme.gold : Theme.warning)
                ctx.fill(Path(rect(c).insetBy(dx: 1, dy: 1)), with: .color(color.opacity(0.18 + 0.4 * share)))
                if cell >= 22 {
                    ctx.draw(Text(verbatim: "\(value)").font(Theme.mono(9, scaled: false)).foregroundStyle(.white),
                             at: CGPoint(x: rect(c).midX, y: rect(c).midY))
                }
            }
        }
        let path = editor.map.path
        if path.isEmpty {
            // Where the path may start.
            for i in 0..<Board.cells {
                for c in [GridPoint(x: i, y: 0), GridPoint(x: i, y: Board.cells - 1), GridPoint(x: 0, y: i), GridPoint(x: Board.cells - 1, y: i)] {
                    ctx.stroke(Path(rect(c).insetBy(dx: 2, dy: 2)), with: .color(Theme.green.opacity(0.45)), lineWidth: 1)
                }
            }
        } else if let last = path.last {
            let r = rect(last).insetBy(dx: cell * 0.2, dy: cell * 0.2)
            ctx.stroke(Path(ellipseIn: r), with: .color(Theme.green), lineWidth: 2.5)
        }
        if let finger, tool != .path {
            let c = GridPoint(x: Int(finger.x / cell), y: Int(finger.y / cell))
            ctx.stroke(Path(rect(c)), with: .color(.white.opacity(0.8)), lineWidth: 1.5)
        }
    }

    /// iPhone: an enlarged view above the finger, so the cell under it can be seen.
    private func loupe(at point: CGPoint, side: CGFloat) -> some View {
        let radius = Theme.s(54)
        let zoom: CGFloat = 2
        return board(side: side)
            .scaleEffect(zoom, anchor: .topLeading)
            .offset(x: radius - point.x * zoom, y: radius - point.y * zoom)
            .frame(width: radius * 2, height: radius * 2, alignment: .topLeading)
            .clipShape(Circle())
            .overlay(Circle().stroke(Theme.green, lineWidth: 2))
            .overlay(Circle().fill(Theme.green).frame(width: 4, height: 4))
            .position(x: point.x, y: max(radius, point.y - radius * 1.6))
            .allowsHitTesting(false)
    }

    private var hint: some View {
        Text(hintText)
            .font(Theme.mono(12))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(Theme.text)
            .frame(maxWidth: .infinity)
            .opacity(hintShown && finger == nil ? 1 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(!hintShown)
    }

    private var hintText: String {
        switch tool {
        case .path: editor.map.path.isEmpty ? L("Start at the edge and draw the path with your finger")
                                            : L("Draw on from the ring; back over the path to take steps away")
        case .fastLane: L("Tap a straight part of the path: ×\(factor)")
        case .jump: L("Tap the cell the creeps jump to from the end of the path")
        case .obstacle: L("Tap or drag over free cells: \(editor.map.world.objectLabel(slot: slot))")
        case .eraser: L("Removes obstacles, or cuts the path off there")
        }
    }

    private func drawing(side: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                let cellSide = side / CGFloat(Board.cells)
                if finger == nil {
                    editor.beginStroke()
                    haptics.prepare()
                    lastFinger = value.location
                    lastCell = nil
                    trail = [value.location]
                }
                finger = value.location
                // Every cell between the last and this position, so a fast finger misses none.
                let from = lastFinger ?? value.location
                let distance = hypot(value.location.x - from.x, value.location.y - from.y)
                let steps = max(1, Int(distance / (cellSide / 3)))
                for k in 1...steps {
                    let t = CGFloat(k) / CGFloat(steps)
                    let p = CGPoint(x: from.x + (value.location.x - from.x) * t, y: from.y + (value.location.y - from.y) * t)
                    guard p.x >= 0, p.y >= 0, p.x < side, p.y < side else { continue }
                    let c = GridPoint(x: Int(p.x / cellSide), y: Int(p.y / cellSide))
                    // A point every quarter cell, the last few cells.
                    if let end = trail.last, hypot(p.x - end.x, p.y - end.y) < cellSide / 4 {} else { trail.append(p) }
                    if trail.count > 24 { trail.removeFirst(trail.count - 24) }
                    guard c != lastCell else { continue }
                    let first = lastCell == nil
                    let (recent, before) = Self.stretches(trail, length: cellSide)
                    if tool == .path, let last = editor.map.path.last,
                       MapEditor.drawsDiagonal(recent: recent, before: before), hypot(recent.x, recent.y) >= Double(cellSide) / 2 {
                        // A clearly diagonal stroke: one diagonal step once the finger reaches the corner
                        // area towards the next cell; until then nothing (no corner through a neighbour).
                        let dx = Double(p.x / cellSide) - (Double(last.x) + 0.5)
                        let dy = Double(p.y / cellSide) - (Double(last.y) + 0.5)
                        if abs(dx) >= 0.5, abs(dy) >= 0.5, (dx > 0) == (recent.x > 0), (dy > 0) == (recent.y > 0) {
                            lastCell = c
                            let next = GridPoint(x: last.x + (dx > 0 ? 1 : -1), y: last.y + (dy > 0 ? 1 : -1))
                            if editor.drawPath(to: next) { haptics.selectionChanged() }
                            continue
                        }
                        if max(abs(dx), abs(dy)) < 1 { continue }
                    }
                    let heading = recent
                    lastCell = c
                    if touch(c, first: first, heading: heading) { haptics.selectionChanged() }
                }
                lastFinger = value.location
            }
            .onEnded { _ in
                if let c = lastCell {
                    switch tool {
                    case .fastLane: if editor.setFastLane(at: c, factor: factor) { haptics.selectionChanged() }
                    case .jump: if editor.jump(to: c) { haptics.selectionChanged() }
                    default: break
                    }
                }
                editor.endStroke()
                finger = nil
                lastFinger = nil
                lastCell = nil
                trail = []
                refresh()
            }
    }

    /// The finger's direction over its last stretch of about `length` and over the stretch before that
    /// (nil while the stroke is shorter).
    static func stretches(_ trail: [CGPoint], length: CGFloat) -> (recent: (x: Double, y: Double), before: (x: Double, y: Double)?) {
        func back(from i: Int) -> Int? {
            var j = i
            while j > 0 {
                j -= 1
                if hypot(trail[i].x - trail[j].x, trail[i].y - trail[j].y) >= length { return j }
            }
            return nil
        }
        func vector(_ a: Int, _ b: Int) -> (x: Double, y: Double) {
            (x: Double(trail[b].x - trail[a].x), y: Double(trail[b].y - trail[a].y))
        }
        guard let end = trail.indices.last else { return ((0, 0), nil) }
        guard let middle = back(from: end) else { return (vector(0, end), nil) }
        return (vector(middle, end), back(from: middle).map { vector($0, middle) })
    }

    /// A cell under the finger; returns whether the map changed.
    private func touch(_ c: GridPoint, first: Bool, heading: (x: Double, y: Double)) -> Bool {
        switch tool {
        case .path: editor.drawPath(to: c, heading: heading)
        case .obstacle: first ? editor.toggleObstacle(at: c, slot: slot) : editor.placeObstacle(at: c, slot: slot)
        case .eraser: editor.erase(at: c)
        case .fastLane, .jump: false   // on lifting the finger
        }
    }

    /// Draws the map anew in the background; the newest change wins.
    private func render() {
        renderTask?.cancel()
        let map = editor.map
        renderTask = Task {
            let image = await Task.detached(priority: .userInitiated) {
                CustomMapLibrary.draftImage(map, size: MapRenderer.thumbnailSize, startAndFinish: true)
            }.value
            guard !Task.isCancelled, let image else { return }
            picture = image
        }
    }

    private func refresh() {
        let map = editor.map
        let results = map.validate()
        info = Info(length: map.cellLength, tempo: editor.tempo, results: results,
                    towerValues: editor.towerValues(), isValid: results.allSatisfy(\.passed))
    }

    // MARK: Side panel

    private var sidePanel: some View {
        VStack(alignment: .leading, spacing: Theme.s(12)) {
            section(L("World"))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: Theme.s(86)), spacing: Theme.s(6))], spacing: Theme.s(6)) {
                ForEach(CustomMap.World.allCases, id: \.self) { world in
                    chip(world.label, selected: editor.map.world == world) {
                        editor.setWorld(world)
                        refresh()
                    }
                }
            }
            section(L("Obstacles"))
            HStack(spacing: Theme.s(6)) {
                ForEach(Array(CustomMap.slots), id: \.self) { s in
                    Button {
                        slot = s
                        tool = .obstacle
                    } label: {
                        VStack(spacing: Theme.s(2)) {
                            Image(uiImage: ObstacleIcons.image(editor.map.world, slot: s))
                                .resizable().frame(width: Theme.s(40), height: Theme.s(40))
                            Text(editor.map.world.objectLabel(slot: s)).font(Theme.mono(10)).lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(Theme.s(3))
                        .foregroundStyle(Theme.text)
                        .background(RoundedRectangle(cornerRadius: Theme.s(5)).fill(Theme.panel))
                        .overlay(RoundedRectangle(cornerRadius: Theme.s(5))
                            .stroke(tool == .obstacle && slot == s ? Theme.green : Color.gray.opacity(0.3),
                                    lineWidth: tool == .obstacle && slot == s ? 2 : 1))
                    }
                    .buttonStyle(ClickButtonStyle())
                }
            }
            Toggle(isOn: $showTowerValues) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(L("Tower value")).font(Theme.mono(14)).foregroundStyle(Theme.text)
                    Text(L("How much of the path a tower there reaches")).font(Theme.mono(11)).foregroundStyle(.gray)
                }
            }
            .tint(Theme.green)
            section(L("Rules"))
            VStack(alignment: .leading, spacing: Theme.s(3)) {
                // Size and coordinates are checked too, but no drawing in the editor can break them.
                ForEach(info.results.filter { $0.passed == false || ($0.rule != .size && $0.rule != .coordinates) },
                        id: \.rule) { result in
                    HStack(alignment: .firstTextBaseline, spacing: Theme.s(6)) {
                        Circle().fill(result.passed ? Theme.green : Theme.warning)
                            .frame(width: Theme.s(8), height: Theme.s(8))
                        Text(result.rule.label(result)).font(Theme.mono(12))
                            .foregroundStyle(result.passed ? Theme.text : Theme.warning)
                    }
                }
            }
            Text(infoLine).font(Theme.mono(12)).foregroundStyle(Theme.gold)
            Button(L("Test game")) {
                guard save() else { return }
                onTestGame(editor.map)
            }
            .buttonStyle(MenuButtonStyle(minWidth: 0, fill: true, shrinks: true))
            .disabled(!info.isValid)
            .opacity(info.isValid ? 1 : 0.45)
            if !info.isValid {
                Text(L("A test game can start once every rule is green.")).font(Theme.mono(11)).foregroundStyle(.gray)
            }
        }
        .padding(.bottom, Theme.s(8))
    }

    private var infoLine: String {
        var parts = [L("Length \(info.length)")]
        if let tempo = info.tempo { parts.append(tempo.caption) }
        return parts.joined(separator: " · ")
    }

    private func section(_ title: String) -> some View {
        Text(title).font(Theme.pixel(10)).foregroundStyle(Theme.green)
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(Theme.mono(13)).lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Theme.s(5))
                .foregroundStyle(selected ? Color.black : Theme.text)
                .background(RoundedRectangle(cornerRadius: Theme.s(5)).fill(selected ? Theme.green : Theme.panel))
        }
        .buttonStyle(ClickButtonStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension MapEditor.Tool {
    var label: String {
        switch self {
        case .path: L("Path")
        case .fastLane: L("Fast lane")
        case .jump: L("Jump")
        case .obstacle: L("Obstacle")
        case .eraser: L("Eraser")
        }
    }

    var symbol: String {
        switch self {
        case .path: "scribble"
        case .fastLane: "forward.fill"
        case .jump: "arrow.up.right.circle"
        case .obstacle: "tree.fill"
        case .eraser: "eraser"
        }
    }
}

/// Pictures of the obstacles for the editor's palette, cut out of a drawn map (once per world).
@MainActor
enum ObstacleIcons {
    private static var cache: [CustomMap.World: [Int: UIImage]] = [:]

    static func image(_ world: CustomMap.World, slot: Int) -> UIImage {
        if let image = cache[world]?[slot] { return image }
        var icons: [Int: UIImage] = [:]
        // The four obstacles in a row on an empty map, each with room around it.
        var decorations: [GridPoint: Int] = [:]
        for s in CustomMap.slots { decorations[GridPoint(x: 4 * s - 3, y: 1)] = s }
        let size = 640
        if let picture = MapRenderer.render(CustomMap(name: "icons", world: world, path: [], decorations: decorations), size: size) {
            let cell = Double(size) / Double(Board.cells)
            for s in CustomMap.slots {
                let crop = CGRect(x: (Double(4 * s - 3) - 0.35) * cell, y: 0.65 * cell, width: 1.7 * cell, height: 1.7 * cell)
                if let part = picture.cropping(to: crop) { icons[s] = UIImage(cgImage: part) }
            }
        }
        cache[world] = icons
        return icons[slot] ?? UIImage()
    }
}
