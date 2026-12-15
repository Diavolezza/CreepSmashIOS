import SwiftUI
import Charts
import CreepSmashCore

/// One line of a course chart: a player.
struct Series: Identifiable {
    let id: Int
    let name: String
    /// Index of the player in the game; nil for older records (you / opponent only).
    let index: Int?
    let mine: Bool

    var color: Color { GameReportView.colors[id % GameReportView.colors.count] }
    var dash: [CGFloat] { GameReportView.dashes[id % GameReportView.dashes.count] }
}

/// One measure of all players over the game time. Touching the chart shows the values at that moment.
struct CourseChart: View {
    let title: String
    let symbol: String
    let summary: GameSummary
    let series: [Series]
    /// The measure for one player.
    let value: (PlayerSample) -> Int
    /// The same measure in older records (you or the opponent).
    let legacy: (GameSample, Bool) -> Int?
    @State private var selectedMinute: Double?

    private struct Point: Identifiable {
        let id = UUID()
        let minute: Double
        let value: Int
        let player: String
    }

    /// Game time in minutes (counted from the start, after the countdown).
    private func minute(_ sample: GameSample) -> Double {
        Double(max(0, sample.tick - Rules.standard.startTick)) * Double(Rules.standard.tickMilliseconds) / 60_000
    }

    private func value(_ sample: GameSample, _ line: Series) -> Int? {
        if let index = line.index, let players = sample.players, players.indices.contains(index) {
            return value(players[index])
        }
        return legacy(sample, line.mine)
    }

    private var points: [Point] {
        summary.samples.flatMap { s in
            series.compactMap { line in value(s, line).map { Point(minute: minute(s), value: $0, player: line.name) } }
        }
    }

    /// The sample closest to the touched moment.
    private var selected: GameSample? {
        guard let selectedMinute else { return nil }
        return summary.samples.min { abs(minute($0) - selectedMinute) < abs(minute($1) - selectedMinute) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.s(8)) {
            Label(title, systemImage: symbol).font(Theme.pixel(11)).foregroundStyle(Theme.green)
            // Legend: one entry per player, with the line's color and dash.
            HStack(spacing: Theme.s(12)) {
                ForEach(series) { legend($0) }
            }
            Chart {
                ForEach(points) { p in
                    LineMark(x: .value(L("Minute"), p.minute), y: .value(title, p.value))
                        .foregroundStyle(by: .value(L("Player"), p.player))
                        .lineStyle(by: .value(L("Player"), p.player))
                        .interpolationMethod(.stepEnd)
                }
                if let s = selected {
                    RuleMark(x: .value(L("Minute"), minute(s)))
                        .foregroundStyle(Color.gray.opacity(0.6))
                        .annotation(position: .top, overflowResolution: .init(x: .fit, y: .disabled)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(HallOfFameView.minutes(Int(minute(s) * 60)))
                                    .foregroundStyle(.gray)
                                ForEach(series) { line in
                                    Text("\(line.name): \(value(s, line).map(Format.credits) ?? "–")")
                                }
                            }
                            .font(Theme.mono(14))
                            .foregroundStyle(Theme.text)
                            .padding(6)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.9)))
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.5)))
                        }
                }
            }
            .chartForegroundStyleScale(domain: series.map(\.name), range: series.map(\.color))
            .chartLineStyleScale(domain: series.map(\.name),
                                 range: series.map { StrokeStyle(lineWidth: 2, dash: $0.dash) })
            .chartLegend(.hidden)
            .chartXSelection(value: $selectedMinute)
            .chartXAxis {
                AxisMarks { value in
                    AxisGridLine().foregroundStyle(Color.gray.opacity(0.2))
                    AxisValueLabel {
                        if let m = value.as(Double.self) { Text("\(Int(m)) min").font(Theme.mono(14)) }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisGridLine().foregroundStyle(Color.gray.opacity(0.2))
                    AxisValueLabel {
                        if let v = value.as(Int.self) { Text(Format.short(v)).font(Theme.mono(14)) }
                    }
                }
            }
            .frame(height: Theme.s(170))
        }
        .padding(Theme.s(12))
        .background(RoundedRectangle(cornerRadius: Theme.s(8)).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: Theme.s(8)).stroke(Theme.dimGreen.opacity(0.6)))
    }

    private func legend(_ line: Series) -> some View {
        HStack(spacing: Theme.s(4)) {
            Path { p in p.move(to: CGPoint(x: 0, y: 1.5)); p.addLine(to: CGPoint(x: Theme.s(18), y: 1.5)) }
                .stroke(line.color, style: StrokeStyle(lineWidth: 3, dash: line.dash))
                .frame(width: Theme.s(18), height: 3)
            Text(line.name).font(Theme.mono(14)).foregroundStyle(Theme.text).lineLimit(1)
        }
    }
}

/// The own defense over the game time, per income round: what the towers could have shot away if creeps
/// had passed them all the time (installed capacity) and what arrived (attack). The gap between them is
/// defense that stood idle – overprovisioning, as in a data center. Red dots mark the rounds in which lives
/// were lost: there the capacity was too small for the peak.
struct CapacityChart: View {
    let summary: GameSummary
    let player: Int
    @State private var selectedMinute: Double?

    private struct Round {
        let minute: Double
        let capacity: Int
        let attack: Int
        let livesLost: Int
        /// Attack in relation to capacity, in percent.
        var utilization: Int? { capacity > 0 ? attack * 100 / capacity : nil }
    }

    private struct Point: Identifiable {
        let id = UUID()
        let minute: Double
        let value: Int
        let line: String
    }

    private var names: [String] { [L("Capacity"), L("Incoming")] }
    /// Name of the series dimension (not shown; a constant so Xcode does not take it as a text to translate).
    private static let series = "Line"
    private var colors: [Color] { [Theme.dimGreen, GameReportView.colors[2]] }
    private let dashes: [[CGFloat]] = [[7, 4], []]

    private func minute(_ sample: GameSample) -> Double {
        Double(max(0, sample.tick - Rules.standard.startTick)) * Double(Rules.standard.tickMilliseconds) / 60_000
    }

    private var rounds: [Round] {
        let samples = summary.samples.filter { ($0.players?.count ?? 0) > player }
        guard samples.count >= 2 else { return [] }
        let full = max(1, summary.incomeRoundTicks)
        var rounds: [Round] = []
        for i in 1..<samples.count {
            guard let now = samples[i].players?[player], let before = samples[i - 1].players?[player] else { continue }
            let ticks = samples[i].tick - samples[i - 1].tick
            let attack = max(0, (now.arrived ?? 0) - (before.arrived ?? 0))
            let lives = max(0, before.lives - now.lives)
            // The last round is usually cut short by the end of the game. Shown per full round, so the
            // capacity does not seem to drop at the end: the attack is scaled up to a full round. A rest of
            // less than half a round would be guessed too roughly – it is added to the round before.
            if ticks < full / 2, let last = rounds.popLast() {
                rounds.append(Round(minute: last.minute, capacity: last.capacity, attack: last.attack + attack,
                                    livesLost: last.livesLost + lives))
                continue
            }
            rounds.append(Round(minute: minute(samples[i]), capacity: before.capacity ?? 0,
                                attack: ticks < full ? attack * full / max(1, ticks) : attack, livesLost: lives))
        }
        return rounds
    }

    private var points: [Point] {
        rounds.flatMap { r in
            [Point(minute: r.minute, value: r.capacity, line: names[0]), Point(minute: r.minute, value: r.attack, line: names[1])]
        }
    }

    private var selected: Round? {
        guard let selectedMinute else { return nil }
        return rounds.min { abs($0.minute - selectedMinute) < abs($1.minute - selectedMinute) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.s(8)) {
            Label(L("Defense: capacity and attack"), systemImage: "shield.lefthalf.filled")
                .font(Theme.pixel(11)).foregroundStyle(Theme.green)
            HStack(spacing: Theme.s(12)) {
                ForEach(names.indices, id: \.self) { legend($0) }
                HStack(spacing: Theme.s(4)) {
                    Circle().fill(Theme.warning).frame(width: Theme.s(9), height: Theme.s(9))
                    Text(L("Lives lost")).font(Theme.mono(14)).foregroundStyle(Theme.text).lineLimit(1)
                }
            }
            Chart {
                ForEach(points) { p in
                    LineMark(x: .value(L("Minute"), p.minute), y: .value(L("Health"), p.value))
                        .foregroundStyle(by: .value(Self.series, p.line))
                        .lineStyle(by: .value(Self.series, p.line))
                        .interpolationMethod(.stepEnd)
                }
                // Rounds with lives lost: a red dot on the attack, the larger the more lives.
                ForEach(rounds.filter { $0.livesLost > 0 }, id: \.minute) { r in
                    PointMark(x: .value(L("Minute"), r.minute), y: .value(L("Health"), r.attack))
                        .symbolSize(CGFloat(min(8, r.livesLost)) * 30 + 30)
                        .foregroundStyle(Theme.warning)
                }
                if let r = selected {
                    RuleMark(x: .value(L("Minute"), r.minute))
                        .foregroundStyle(Color.gray.opacity(0.6))
                        .annotation(position: .top, overflowResolution: .init(x: .fit, y: .disabled)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(HallOfFameView.minutes(Int(r.minute * 60))).foregroundStyle(.gray)
                                Text(verbatim: "\(names[0]): \(Format.short(r.capacity))")
                                Text(verbatim: "\(names[1]): \(Format.short(r.attack))")
                                if let utilization = r.utilization {
                                    Text(L("Utilization \(utilization) %"))
                                }
                                if r.livesLost > 0 {
                                    Text(verbatim: "\(L("Lives lost")): \(r.livesLost)").foregroundStyle(Theme.warning)
                                }
                            }
                            .font(Theme.mono(14))
                            .foregroundStyle(Theme.text)
                            .padding(6)
                            .background(RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.9)))
                            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.5)))
                        }
                }
            }
            .chartForegroundStyleScale(domain: names, range: colors)
            .chartLineStyleScale(domain: names, range: dashes.map { StrokeStyle(lineWidth: 2, dash: $0) })
            .chartLegend(.hidden)
            .chartXSelection(value: $selectedMinute)
            .chartXAxis {
                AxisMarks { value in
                    AxisGridLine().foregroundStyle(Color.gray.opacity(0.2))
                    AxisValueLabel {
                        if let m = value.as(Double.self) { Text("\(Int(m)) min").font(Theme.mono(14)) }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisGridLine().foregroundStyle(Color.gray.opacity(0.2))
                    AxisValueLabel {
                        if let v = value.as(Int.self) { Text(Format.short(v)).font(Theme.mono(14)) }
                    }
                }
            }
            .frame(height: Theme.s(190))
            Text(caption).font(Theme.mono(14)).foregroundStyle(.gray)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Theme.s(12))
        .background(RoundedRectangle(cornerRadius: Theme.s(8)).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: Theme.s(8)).stroke(Theme.dimGreen.opacity(0.6)))
    }

    private var caption: String {
        let seconds = summary.incomeRoundTicks * Rules.standard.tickMilliseconds / 1000
        var text = L("Per income round (\(seconds) s). Capacity: what your towers could shoot away if creeps passed them all the time – without splash and slowing. Where the attack is higher, those towers did the rest; red dots show where the defense was not enough.")
        if let defense = summary.myDefense, defense.zombieTowers > 0 {
            text += " " + L("Zombie towers at the end: \(defense.zombieTowers), together \(Format.credits(defense.zombieValue)) credits.")
        }
        return text
    }

    private func legend(_ i: Int) -> some View {
        HStack(spacing: Theme.s(4)) {
            Path { p in p.move(to: CGPoint(x: 0, y: 1.5)); p.addLine(to: CGPoint(x: Theme.s(18), y: 1.5)) }
                .stroke(colors[i], style: StrokeStyle(lineWidth: 3, dash: dashes[i]))
                .frame(width: Theme.s(18), height: 3)
            Text(names[i]).font(Theme.mono(14)).foregroundStyle(Theme.text).lineLimit(1)
        }
    }
}
