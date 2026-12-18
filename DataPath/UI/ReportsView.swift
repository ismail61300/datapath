import Charts
import SwiftUI

/// What the Reports window shows for one segment and page; pure so it can be tested.
struct ReportsData {
    enum Kind: CaseIterable { case session, day, week, month
        var period: Period? { switch self { case .session: nil; case .day: .day; case .week: .week; case .month: .month } }
    }
    struct Row: Identifiable, Equatable { var id: String; var name: String; var inn: UInt64; var out: UInt64; var total: UInt64 }
    struct Bar: Identifiable, Equatable { var day: Date; var bytes: UInt64; var id: Date { day } }

    var rows: [Row] = []
    var bars: [Bar] = []
    /// Network key ("hotspot" / "ssid:<name>") and bytes, largest first.
    var networks: [(key: String, bytes: UInt64)] = []
    var range: (from: Date, to: Date)?
    var canGoBack = false
    var totalIn: UInt64 { rows.reduce(0) { $0 + $1.inn } }
    var totalOut: UInt64 { rows.reduce(0) { $0 + $1.out } }
    var total: UInt64 { rows.reduce(0) { $0 + $1.total } }

    /// `offset` periods before the one containing `now`. The day chart shows the 7 days ending on that day.
    static func build(kind: Kind, offset: Int, log: UsageLog, session: [String: UInt64], now: Date = Date(),
                      calendar: Calendar = .current) -> ReportsData {
        var names: [String: String] = [:]
        for day in log.days.keys.sorted() { for (id, e) in log.days[day]! { names[id] = e.name } }
        guard let period = kind.period else {
            var d = ReportsData()
            d.rows = session.map { Row(id: $0.key, name: names[$0.key] ?? $0.key, inn: 0, out: 0, total: $0.value) }
                .sorted { ($0.total, $1.name) > ($1.total, $0.name) }
            return d
        }
        let unit: Calendar.Component = switch period { case .day: .day; case .week: .weekOfYear; case .month: .month }
        func anchor(_ back: Int) -> Date { calendar.date(byAdding: unit, value: -back, to: now)! }
        func range(_ back: Int) -> (from: Date, to: Date) { period.range(containing: anchor(back), calendar: calendar) }
        let r = range(offset)
        var d = ReportsData()
        d.range = r
        d.rows = log.entries(in: period, containing: anchor(offset), calendar: calendar)
            .map { Row(id: $0.key, name: $0.value.name, inn: $0.value.bytesIn, out: $0.value.bytesOut, total: $0.value.total) }
            .filter { $0.total > 0 }
            .sorted { ($0.total, $1.name) > ($1.total, $0.name) }
        let from = period == .day ? calendar.date(byAdding: .day, value: -6, to: r.from)! : r.from
        var day = calendar.startOfDay(for: from)
        while day <= r.to {
            let bytes = log.days[UsageLog.dayKey(day, calendar: calendar)]?.values.reduce(0) { $0 + $1.total } ?? 0
            d.bars.append(Bar(day: day, bytes: bytes))
            day = calendar.date(byAdding: .day, value: 1, to: day)!
        }
        let a = UsageLog.dayKey(r.from, calendar: calendar), b = UsageLog.dayKey(r.to, calendar: calendar)
        var nets: [String: UInt64] = [:]
        for (k, perNet) in log.networks where k >= a && k <= b { for (n, v) in perNet { nets[n, default: 0] += v } }
        d.networks = nets.filter { $0.value > 0 }.map { ($0.key, $0.value) }.sorted { ($0.1, $1.0) > ($1.1, $0.0) }
        if let oldest = log.days.keys.min() { d.canGoBack = UsageLog.dayKey(range(offset + 1).to, calendar: calendar) >= oldest }
        return d
    }
}

struct ReportsRoot: View {
    let model: AppModel
    var body: some View {
        ReportsView(log: model.log, session: model.session, sessionStart: model.sessionStart)
    }
}

struct ReportsView: View {
    let log: UsageLog
    let session: [String: UInt64]
    let sessionStart: Date?
    @State var kind: ReportsData.Kind = .day
    @State private var offset = 0

    var body: some View {
        let data = ReportsData.build(kind: kind, offset: offset, log: log, session: session)
        VStack(spacing: 8) {
            Picker(L(.reports), selection: $kind) {
                ForEach(ReportsData.Kind.allCases, id: \.self) { Text(title($0)).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .onChange(of: kind) { _, _ in offset = 0 }
            navigation(data)
            summary(data)
            if kind != .session { chart(data) }
            list(data)
            if !data.networks.isEmpty { networks(data) }
        }
        .padding(Metrics.panelPadding)
        .frame(minWidth: 480, minHeight: 600)
    }

    private func title(_ k: ReportsData.Kind) -> String {
        switch k { case .session: L(.session); case .day: L(.day); case .week: L(.week); case .month: L(.month) }
    }

    // MARK: Parts

    private func navigation(_ data: ReportsData) -> some View {
        HStack {
            if kind == .session {
                Text(sessionStart.map { L(.since, $0.formatted(.dateTime.hour().minute().locale(L.lang.locale))) } ?? L(.noData))
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                Button { offset += 1 } label: { Image(systemName: "chevron.backward") }
                    .disabled(!data.canGoBack)
                    .accessibilityLabel(L(.previous))
                Spacer()
                Text(rangeTitle(data)).font(.system(size: 13, weight: .semibold))
                Spacer()
                Button { offset -= 1 } label: { Image(systemName: "chevron.forward") }
                    .disabled(offset == 0)
                    .accessibilityLabel(L(.next))
            }
        }
        .buttonStyle(.borderless)
        .frame(height: Metrics.controlSize)
        .padding(.horizontal, 4)
    }

    private func rangeTitle(_ data: ReportsData) -> String {
        guard let r = data.range else { return "" }
        let loc = L.lang.locale
        switch kind {
        case .day: return r.from.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(loc))
        case .week: return r.from.formatted(.dateTime.day().month(.abbreviated).locale(loc)) + " – " + r.to.formatted(.dateTime.day().month(.abbreviated).locale(loc))
        default: return r.from.formatted(.dateTime.month(.wide).year().locale(loc))
        }
    }

    private func summary(_ data: ReportsData) -> some View {
        Card {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L(.total)).font(.system(size: 11)).foregroundStyle(.secondary)
                    Text(L.bytes(data.total)).font(.system(size: 22, weight: .semibold).monospacedDigit())
                }
                Spacer()
                if kind != .session { UsageText(inn: data.totalIn, out: data.totalOut, size: 13) }
            }
            .padding(.horizontal, 4)
        }
    }

    private func chart(_ data: ReportsData) -> some View {
        Card {
            Chart(data.bars) { bar in
                BarMark(x: .value("day", bar.day, unit: .day), y: .value("bytes", bar.bytes))
                    .foregroundStyle(.tint)
                    .cornerRadius(2)
            }
            .chartYAxis {
                AxisMarks { v in
                    AxisGridLine()
                    AxisValueLabel { if let n = v.as(Double.self) { Text(n <= 0 ? "0" : L.bytes(UInt64(n))).font(.system(size: 9)) } }
                }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: data.bars.count > 10 ? 5 : 1)) {
                    AxisValueLabel(format: .dateTime.day())
                }
            }
            .frame(height: 120)
            .padding(4)
        }
    }

    private func list(_ data: ReportsData) -> some View {
        Card {
            if data.rows.isEmpty {
                Text(L(.noData)).foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(data.rows) { row in
                            HStack(spacing: 10) {
                                AppIcon.view(for: row.id).frame(width: 24, height: 24)
                                Text(AppIdentity.display(id: row.id, name: row.name)).font(.system(size: 13, weight: .medium)).lineLimit(1)
                                Spacer(minLength: 8)
                                if kind != .session { UsageText(inn: row.inn, out: row.out).foregroundStyle(.secondary) }
                                Text(L.bytes(row.total))
                                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                                    .frame(minWidth: 70, alignment: .trailing)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                        }
                    }
                }
                .scrollIndicators(.never)
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func networks(_ data: ReportsData) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                Text(L(.byNetwork)).font(.system(size: 11)).foregroundStyle(.secondary)
                ForEach(data.networks, id: \.key) { n in
                    HStack {
                        Label(n.key == NetKey.hotspot ? L(.reasonHotspot) : String(n.key.drop(while: { $0 != ":" }).dropFirst()),
                              systemImage: n.key == NetKey.hotspot ? "personalhotspot" : "wifi")
                            .font(.system(size: 13))
                        Spacer()
                        Text(L.bytes(n.bytes)).font(.system(size: 13, weight: .semibold).monospacedDigit())
                    }
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
        }
    }
}
