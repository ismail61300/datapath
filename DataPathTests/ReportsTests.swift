import XCTest
@testable import DataPath

final class ReportsTests: XCTestCase {
    private let cal = Calendar(identifier: .gregorian)
    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date { cal.date(from: DateComponents(year: y, month: m, day: d, hour: 12))! }

    func testWeekTotalsBarsNetworksAndPaging() {
        var log = UsageLog()
        log.add(id: "a", name: "A", bytesIn: 100, bytesOut: 10, on: "2026-05-05")
        log.add(id: "a", name: "A", bytesIn: 50, bytesOut: 0, on: "2026-05-06")
        log.add(id: "b", name: "B", bytesIn: 1, bytesOut: 1, on: "2026-04-28")
        log.addNetwork(keys: [NetKey.hotspot], bytes: 160, on: "2026-05-05")
        let now = date(2026, 5, 6)
        let d = ReportsData.build(kind: .week, offset: 0, log: log, session: [:], now: now, calendar: cal)
        XCTAssertEqual(d.rows, [.init(id: "a", name: "A", inn: 150, out: 10, total: 160)])
        XCTAssertEqual(d.bars.count, 7)
        XCTAssertEqual(d.bars.map(\.bytes).reduce(0, +), 160)
        XCTAssertEqual(d.networks.first?.key, NetKey.hotspot)
        XCTAssertTrue(d.canGoBack)
        let prev = ReportsData.build(kind: .week, offset: 1, log: log, session: [:], now: now, calendar: cal)
        XCTAssertEqual(prev.rows.map(\.id), ["b"])
        XCTAssertFalse(ReportsData.build(kind: .week, offset: 1, log: log, session: [:], now: now, calendar: cal).canGoBack)
    }

    func testSessionUsesSessionBytesWithKnownNames() {
        var log = UsageLog()
        log.add(id: "a", name: "Alpha", bytesIn: 1, bytesOut: 0, on: "2026-05-05")
        let d = ReportsData.build(kind: .session, offset: 0, log: log, session: ["a": 40, "z": 90])
        XCTAssertEqual(d.rows.map(\.id), ["z", "a"])
        XCTAssertEqual(d.rows[1].name, "Alpha")
        XCTAssertEqual(d.total, 130)
    }

    @MainActor func testRateTextAndMenuBarImageWidth() {
        XCTAssertTrue(L.rate(0).hasPrefix("0"))
        XCTAssertTrue(L.rate(2_500_000).contains("MB"))
        let a = MenuBarSpeed.image(.init(up: L.rate(0), down: L.rate(0)))
        let b = MenuBarSpeed.image(.init(up: L.rate(1_234_567), down: L.rate(88_000)))
        XCTAssertEqual(a.size.width, b.size.width)
    }

    func testBitRateFormatting() {
        let en = Locale(identifier: "en")
        XCTAssertEqual(Localizer.bitRate(0, locale: en), "0 Kbps")
        XCTAssertEqual(Localizer.bitRate(32_000, locale: en), "256 Kbps")
        XCTAssertEqual(Localizer.bitRate(1_200_000, locale: en), "9.6 Mbps")
        XCTAssertEqual(Localizer.bitRate(125_000_000, locale: en), "1 Gbps")
    }

    @MainActor func testSpeedUnitsSwitchRate() {
        let saved = L.speedUnits
        defer { L.speedUnits = saved }
        L.speedUnits = .bits
        XCTAssertTrue(L.rate(1_200_000).hasSuffix("Mbps"))
        L.speedUnits = .bytes
        XCTAssertTrue(L.rate(1_200_000).contains("MB"))
    }

    func testCSVExportEscapesAndKeepsColumns() {
        var log = UsageLog()
        log.add(id: "a.b", name: "Foo, \"Bar\"", bytesIn: 5, bytesOut: 2, active: true, on: "2026-05-05")
        log.add(id: "c", name: "C", bytesIn: 1, bytesOut: 0, on: "2026-05-04")
        let lines = UsageExport.csv(log).split(separator: "\n").map(String.init)
        XCTAssertEqual(lines, [UsageExport.header, "2026-05-04,c,C,1,0,0", "2026-05-05,a.b,\"Foo, \"\"Bar\"\"\",5,2,7"])
    }

    func testCSVExportNeutralisesFormulas() {
        var log = UsageLog()
        for (i, n) in ["=1+1", "+x", "-x", "@SUM(A1)", "\tx", "ok=1", " =1", "a;=1", "x\r\n=1"].enumerated() { log.add(id: "i\(i)", name: n, bytesIn: 1, bytesOut: 0, on: "2026-05-05") }
        let csv = UsageExport.csv(log)
        XCTAssertEqual(csv.unicodeScalars.filter { $0 == "\n" }.count, 10)   // header + 9 rows: no injected row
        let names = csv.split(separator: "\n").dropFirst().map { $0.split(separator: ",")[2] }
        XCTAssertEqual(names, ["'=1+1", "'+x", "'-x", "'@SUM(A1)", " x", "ok=1", "' =1", "\"a;=1\"", "x  =1"])
    }

    func testOverviewTotalsAndTopApps() {
        var log = UsageLog()
        let now = Date()
        let today = UsageLog.dayKey(now)
        for (id, n) in [("a", 10), ("b", 40), ("c", 30), ("d", 20)] { log.add(id: id, name: id, bytesIn: UInt64(n), bytesOut: 1, on: today) }
        let o = MonitoringOverview.make(log: log, now: now)
        XCTAssertEqual(o.today.inn, 100)
        XCTAssertEqual(o.month, o.today)
        XCTAssertEqual(o.topApps.map(\.id), ["b", "c", "d"])
    }

    @MainActor func testResetStatisticsClearsLog() {
        var log = UsageLog()
        log.add(id: "a", name: "A", bytesIn: 5, bytesOut: 0)
        let url = FileManager.default.temporaryDirectory.appending(path: "usage-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url); try? FileManager.default.removeItem(at: url.appendingPathExtension("lock")) }
        let m = AppModel(log: log, rules: [:], store: UsageStore(url: url))
        m.applyFilter = { _, _, _, _ in }
        m.resetStatistics()
        XCTAssertTrue(m.log.days.isEmpty)
        XCTAssertEqual(m.todayTotals.inn, 0)
    }
}
