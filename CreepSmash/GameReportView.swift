import SwiftUI
import Charts
import CreepSmashCore

/// Evaluation of a finished game: key numbers and the course of income and lives of both players.
struct GameReportView: View {
    let summary: GameSummary
    let myName: String
    @Environment(\.dismiss) private var dismiss

    /// Series colors, checked for contrast on the dark panel: you in green, the opponents in violet, orange
    /// and blue. With more than two players the opponents' lines are also dashed differently, so they stay
    /// apart for color-blind players too.
    static let colors: [Color] = [
        Color(red: 0x26 / 255, green: 0xa6 / 255, blue: 0x26 / 255),
        Color(red: 0xa8 / 255, green: 0x5c / 255, blue: 0xe0 / 255),
        Color(red: 0xd9 / 255, green: 0x59 / 255, blue: 0x26 / 255),
        Color(red: 0x39 / 255, green: 0x87 / 255, blue: 0xe5 / 255),
    ]
    static let dashes: [[CGFloat]] = [[], [7, 4], [2, 3], [9, 3, 2, 3]]

    /// Opponent(s) for the title line.
    private var opponentName: String {
        series.count > 2 ? series.dropFirst().map(\.name).joined(separator: ", ") : (series.last?.name ?? L("Opponent"))
    }

    /// One line per player: you first, then the opponents in ring order. Older records only know
    /// "you" and "the opponent".
    private var series: [Series] {
        guard let names = summary.playerNames, let me = summary.me, summary.samples.last?.players != nil else {
            var other = summary.opponentName ?? L("Opponent")
            if other == myName { other += " (2)" }
            return [Series(id: 0, name: myName, index: nil, mine: true), Series(id: 1, name: other, index: nil, mine: false)]
        }
        let order = [me] + (1..<names.count).map { (me + $0) % names.count }
        var used = Set<String>()
        return order.enumerated().map { position, index in
            var name = index == me ? myName : (names[index].isEmpty ? L("Opponent") : names[index])
            // The chart tells the players apart by name, so all names must differ.
            while used.contains(name) { name += " (\(index + 1))" }
            used.insert(name)
            return Series(id: position, name: name, index: index, mine: index == me)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(L("Evaluation")) { withoutSliding { dismiss() } }
                .padding(.horizontal, Theme.s(20))
                .padding(.vertical, Theme.s(10))
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.s(14)) {
                    header
                    numbers
                    if summary.samples.count >= 2 {
                        // Side by side where there is room (landscape), otherwise below each other.
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: Theme.s(320)), spacing: Theme.s(12))],
                                  spacing: Theme.s(12)) {
                            CourseChart(title: L("Income"), symbol: "arrow.up.right", summary: summary, series: series,
                                        value: { $0.income }, legacy: { s, mine in mine ? s.myIncome : s.opponentIncome })
                            CourseChart(title: L("Lives"), symbol: "heart.fill", summary: summary, series: series,
                                        value: { $0.lives }, legacy: { s, mine in mine ? s.myLives : s.opponentLives })
                            // Totals so far (recorded since this version): attack and defense.
                            if summary.samples.last?.myHealthSent != nil {
                                CourseChart(title: L("Attack strength"), symbol: "arrow.up.forward.circle.fill",
                                            summary: summary, series: series, value: { $0.healthSent },
                                            legacy: { s, mine in mine ? s.myHealthSent : s.opponentHealthSent })
                                CourseChart(title: L("Damage by towers"), symbol: "scope",
                                            summary: summary, series: series, value: { $0.damage },
                                            legacy: { s, mine in mine ? s.myDamage : s.opponentDamage })
                            }
                        }
                        // The own defense: installed capacity, attack and what was stopped, per income round.
                        if let me = summary.me, summary.samples.last?.players?.indices.contains(me) == true,
                           summary.samples.last?.players?[me].capacity != nil {
                            CapacityChart(summary: summary, player: me)
                                .id("capacity")
                        }
                    } else {
                        Text(L("The game was too short for a course."))
                            .font(Theme.mono(14)).foregroundStyle(.gray)
                    }
                }
                .padding(.horizontal, Theme.s(20))
                .padding(.vertical, Theme.s(12))
            }
            .background(Theme.background)
            .onAppear {
                // Screenshots: "-reportBottom" shows the end of the evaluation.
                if ProcessInfo.processInfo.arguments.contains("-reportBottom") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { proxy.scrollTo("capacity", anchor: .bottom) }
                }
            }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .pageSizedSheet()
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.s(12)) {
            Text(summary.won ? L("Won") : L("Lost"))
                .font(Theme.pixel(16))
                .foregroundStyle(summary.won ? Theme.green : Theme.warning)
            Text("\(myName) – \(opponentName)").font(Theme.mono(14)).foregroundStyle(Theme.text)
            Spacer(minLength: 0)
            Text(L(key: GameMap.named(summary.mapID)?.name ?? summary.mapID) + " · "
                 + HallOfFameView.minutes(summary.seconds))
                .font(Theme.mono(14)).foregroundStyle(.gray)
        }
    }

    /// A number tile: title, value, optionally a line below (comparison with the opponents).
    private struct Tile {
        let symbol: String, title: String, value: String
        var detail: String? = nil
    }

    private var numbers: some View {
        var items = [
            Tile(symbol: "arrow.up.right", title: L("Creeps sent"), value: Format.credits(summary.creepsSent)),
            Tile(symbol: "scope", title: L("Creeps shot down"), value: Format.credits(summary.creepsKilled)),
            // What the towers standing at the end cost (older records: how many were built).
            summary.towerValue.map { Tile(symbol: "building.2.fill", title: L("Tower value"), value: Format.credits($0)) }
                ?? Tile(symbol: "building.2.fill", title: L("Towers built"), value: Format.credits(summary.towersBuilt)),
            Tile(symbol: "heart.slash.fill", title: L("Lives lost"), value: "\(summary.livesLost)"),
        ]
        if let health = summary.healthSent {
            items.append(Tile(symbol: "arrow.up.forward.circle.fill", title: L("Attack strength"), value: Format.short(health)))
        }
        if let defense = summary.myDefense {
            // Was the service delivered, how much capacity stood idle, how much of the income went into
            // it – each with the opponents' value.
            items.append(Tile(symbol: "shield.lefthalf.filled", title: L("Defense rate"),
                              value: Self.percent(defense.stoppedPermille),
                              detail: comparison(Self.percent(summary.opponentMean(\.stoppedPermille)))))
            items.append(Tile(symbol: "gauge.with.dots.needle.33percent", title: L("Utilization"),
                              value: Self.percent(defense.utilizationPermille),
                              detail: comparison(Self.percent(summary.opponentMean(\.utilizationPermille)))))
            items.append(Tile(symbol: "leaf.fill", title: L("Defense share"),
                              value: Self.percent(defense.towerSharePermille),
                              detail: comparison(Self.percent(summary.opponentMean(\.towerSharePermille)))))
        } else if let damage = summary.damageDealt {
            items.append(Tile(symbol: "scope", title: L("Damage by towers"), value: Format.short(damage)))
        }
        // All tiles equally high: if some have a comparison line, the others get an empty one.
        if items.contains(where: { $0.detail != nil }) {
            items = items.map { var t = $0; t.detail = t.detail ?? " "; return t }
        }
        // Eight tiles (six or four in older records): all in one row, in two rows or in two columns –
        // never a single tile left over.
        return ViewThatFits(in: .horizontal) {
            tiles(items, columns: items.count)
            tiles(items, columns: items.count / 2)
            tiles(items, columns: 2)
        }
    }

    /// "Opponent 81 %" with one opponent, "Ø opponents 81 %" with several.
    private func comparison(_ value: String) -> String {
        (summary.opponentDefense.count > 1 ? L("Ø opponents") : L("Opponent")) + " " + value
    }

    /// Whole percent; just below 100 with one decimal, so that 99.9 % never shows as 100 %.
    static func percent(_ permille: Int?) -> String {
        guard let permille else { return "–" }
        if (990..<1000).contains(permille) {
            return (Double(permille) / 10).formatted(.number.precision(.fractionLength(1)).locale(AppLanguage.current.locale)) + " %"
        }
        return "\(permille >= 1000 ? permille / 10 : min(99, (permille + 5) / 10)) %"
    }

    private func tiles(_ items: [Tile], columns: Int) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: Theme.s(140)), spacing: Theme.s(10)),
                                 count: min(columns, items.count)),
                  spacing: Theme.s(10)) {
            ForEach(items, id: \.title) { tile($0) }
        }
    }

    private func tile(_ item: Tile) -> some View {
        VStack(alignment: .leading, spacing: Theme.s(4)) {
            Label(item.title, systemImage: item.symbol)
                .font(Theme.mono(14)).foregroundStyle(.gray)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Text(item.value).font(Theme.pixel(15)).foregroundStyle(Theme.text).lineLimit(1)
            if let detail = item.detail {
                Text(detail).font(Theme.mono(14)).foregroundStyle(.gray).lineLimit(1)
            }
        }
        .padding(Theme.s(10))
        // Same height for all tiles, whether the title takes one line or two.
        .frame(maxWidth: .infinity, minHeight: Theme.s(item.detail == nil ? 84 : 104), alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: Theme.s(8)).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: Theme.s(8)).stroke(Theme.dimGreen.opacity(0.6)))
    }
}
