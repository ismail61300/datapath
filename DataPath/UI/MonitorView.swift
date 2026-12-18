import Charts
import SwiftUI

/// Plain values for the Live Monitor, so it can be rendered offscreen with sample data.
struct MonitorData {
    struct Row: Identifiable, Equatable { var id: String; var name: String; var inn: Double; var out: Double; var blocked: Bool }
    var total: (inn: Double, out: Double) = (0, 0)
    /// Oldest first, up to 60 one-second samples.
    var history: [(inn: Double, out: Double)] = []
    var rows: [Row] = []

    /// Apps by current speed (idle ones after, by today's usage order).
    @MainActor static func make(_ m: AppModel) -> MonitorData {
        let rows = m.rows.map { r in
            Row(id: r.id, name: r.name, inn: m.rates[r.id]?.inn ?? 0, out: m.rates[r.id]?.out ?? 0,
                blocked: m.blockAll || m.blocked.contains(r.id))
        }
        .enumerated().sorted { a, b in
            let x = a.element.inn + a.element.out, y = b.element.inn + b.element.out
            return x != y ? x > y : a.offset < b.offset
        }.map(\.element)
        return MonitorData(total: m.totalRate, history: m.rateHistory, rows: rows)
    }
}

struct MonitorRoot: View {
    let model: AppModel
    var body: some View { MonitorView(data: .make(model)) }
}

struct MonitorView: View {
    static let onTopKey = "monitorOnTop"
    let data: MonitorData
    @AppStorage(MonitorView.onTopKey) private var onTop = false

    private static let down = Color.blue, up = Color.orange

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                readout("arrow.down", Self.down, data.total.inn)
                readout("arrow.up", Self.up, data.total.out)
            }
            graph
            list
            Toggle(L(.keepOnTop), isOn: $onTop)
                .toggleStyle(.switch)
                .controlSize(.small)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: Metrics.controlSize)
        }
        .padding(Metrics.panelPadding)
        .frame(minWidth: 400, minHeight: 520)
    }

    private func readout(_ symbol: String, _ color: Color, _ rate: Double) -> some View {
        Card {
            HStack(spacing: 8) {
                Image(systemName: symbol).font(.system(size: 16, weight: .bold)).foregroundStyle(color)
                Text(L.rate(rate))
                    .font(.system(size: 24, weight: .semibold).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 4)
            .frame(height: 40)
        }
    }

    private var graph: some View {
        let peak = max(data.history.map { max($0.inn, $0.out) }.max() ?? 0, 100_000)
        return Card {
            Chart {
                ForEach(Array(data.history.enumerated()), id: \.offset) { i, s in
                    let x = i - data.history.count + 1
                    LineMark(x: .value("t", x), y: .value("down", s.inn), series: .value("s", "down"))
                        .foregroundStyle(Self.down)
                        .interpolationMethod(.monotone)
                    LineMark(x: .value("t", x), y: .value("up", s.out), series: .value("s", "up"))
                        .foregroundStyle(Self.up)
                        .interpolationMethod(.monotone)
                }
            }
            .chartXScale(domain: -59...0)
            .chartYScale(domain: 0...peak * 1.1)
            .chartXAxis(.hidden)
            .chartYAxis {
                AxisMarks(position: .trailing) { v in
                    AxisGridLine()
                    AxisValueLabel { if let n = v.as(Double.self) { Text(L.rate(n)).font(.system(size: 9)) } }
                }
            }
            .frame(height: 130)
            .padding(4)
        }
    }

    private var list: some View {
        Card {
            if data.rows.isEmpty {
                Text(L(.idleNow)).foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(data.rows) { row in
                            let idle = row.inn + row.out < 1
                            HStack(spacing: 10) {
                                AppIcon.view(for: row.id).frame(width: 24, height: 24)
                                Text(AppIdentity.display(id: row.id, name: row.name)).font(.system(size: 13, weight: .medium)).lineLimit(1)
                                if row.blocked {
                                    Text(L(.blocked))
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(.red)
                                        .padding(.horizontal, 6).padding(.vertical, 1)
                                        .background(Capsule().fill(Color.red.opacity(0.15)))
                                }
                                Spacer(minLength: 8)
                                rate("arrow.down", row.inn)
                                rate("arrow.up", row.out)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                            .opacity(idle ? 0.45 : 1)
                        }
                    }
                }
                .scrollIndicators(.never)
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func rate(_ symbol: String, _ value: Double) -> some View {
        HStack(spacing: 2) {
            Image(systemName: symbol).font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
            Text(L.rate(value)).font(.system(size: 12).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(width: 92, alignment: .trailing)
    }
}
