import XCTest
@testable import DataPath

final class NettopParserTests: XCTestCase {
    func testParsesPlainAndSpacedNames() {
        XCTAssertEqual(NettopParser.parse(line: "apsd.398,6202,13148,"),
                       NettopSample(name: "apsd", pid: 398, bytesIn: 6202, bytesOut: 13148))
        XCTAssertEqual(NettopParser.parse(line: "Spark Desktop H.1003,273060,517218,"),
                       NettopSample(name: "Spark Desktop H", pid: 1003, bytesIn: 273060, bytesOut: 517218))
        XCTAssertEqual(NettopParser.parse(line: "Browser Helper .1261,70605,25104,")?.name, "Browser Helper ")
        XCTAssertEqual(NettopParser.parse(line: "com.foo.bar.77,1,2,")?.name, "com.foo.bar")
    }

    func testRejectsHeaderAndGarbage() {
        XCTAssertNil(NettopParser.parse(line: ",bytes_in,bytes_out,"))
        XCTAssertTrue(NettopParser.isHeader(",bytes_in,bytes_out,"))
        XCTAssertNil(NettopParser.parse(line: ""))
        XCTAssertNil(NettopParser.parse(line: "nopid,1,2,"))
        XCTAssertNil(NettopParser.parse(line: "a.1,x,2,"))
    }

    func testDeltas() {
        var t = DeltaTracker()
        func s(_ pid: Int32, _ i: UInt64, _ o: UInt64) -> NettopSample { NettopSample(name: "a", pid: pid, bytesIn: i, bytesOut: o) }
        XCTAssertTrue(t.delta(for: s(1, 100, 50)) == (0, 0))   // first batch: baseline only
        t.endBatch()
        XCTAssertTrue(t.delta(for: s(1, 160, 70)) == (60, 20))
        XCTAssertTrue(t.delta(for: s(2, 7, 3)) == (7, 3))      // new process after priming counts fully
        t.endBatch()
        XCTAssertTrue(t.delta(for: s(1, 10, 5)) == (10, 5))    // counter dropped: new value is all new traffic
        XCTAssertTrue(t.delta(for: s(2, 9, 3)) == (2, 0))
    }

    func testVanishedPidsAreForgotten() {
        var t = DeltaTracker()
        func s(_ pid: Int32, _ i: UInt64) -> NettopSample { NettopSample(name: "a", pid: pid, bytesIn: i, bytesOut: 0) }
        _ = t.delta(for: s(1, 100)); _ = t.delta(for: s(2, 100))
        XCTAssertEqual(t.endBatch(), [])
        _ = t.delta(for: s(1, 150))
        XCTAssertEqual(t.endBatch(), [2])                      // pid 2 absent
        XCTAssertTrue(t.delta(for: s(2, 40)) == (40, 0))       // reused pid starts from zero
    }
}

@MainActor
final class UsageMonitorTests: XCTestCase {
    func testPtyCarriageReturnsAreStripped() {
        let m = UsageMonitor()
        let got = m.handle(lines: [",bytes_in,bytes_out,\r", "a.1,10,5,\r", ",bytes_in,bytes_out,\r", "a.1,30,9,\r", ",bytes_in,bytes_out,\r"])
        XCTAssertEqual(got.count, 1)
        XCTAssertEqual(got.first?.first?.bytesIn, 20)
        XCTAssertEqual(got.first?.first?.bytesOut, 4)
    }
}

final class UsageTests: XCTestCase {
    func testAccumulateTodayAndMonth() {
        var log = UsageLog()
        log.add(id: "a", name: "A", bytesIn: 10, bytesOut: 1, on: "2026-05-02")
        log.add(id: "a", name: "A", bytesIn: 5, bytesOut: 2, on: "2026-05-30")
        log.add(id: "a", name: "A", bytesIn: 99, bytesOut: 99, on: "2026-04-30")
        XCTAssertEqual(log.today(on: "2026-05-30")["a"]?.total, 7)
        XCTAssertEqual(log.month(of: "2026-05-30")["a"]?.bytesIn, 15)
    }

    func testStoreRoundTripAndCorruptFile() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let store = UsageStore(url: dir.appending(path: "usage.json"))
        var log = UsageLog()
        log.add(id: "a", name: "A", bytesIn: 1, bytesOut: 2)
        store.saveSync(log)
        XCTAssertEqual(store.load(), log)
        try Data("{not json".utf8).write(to: store.url)
        XCTAssertEqual(store.load(), UsageLog())  // no crash
        try Data("{not json".utf8).write(to: store.url)
        XCTAssertEqual(store.load(), UsageLog())  // a second corrupt file must not fail on the first one's name
    }
}

final class RulesTests: XCTestCase {
    func testActivation() {
        typealias R = Rules
        XCTAssertEqual(R.activation(mode: .auto, expensive: true, ssid: nil, marked: []), .hotspot)
        XCTAssertNil(R.activation(mode: .auto, expensive: false, ssid: "Home", marked: []))
        XCTAssertEqual(R.activation(mode: .auto, expensive: false, ssid: "Phone", marked: ["Phone"]), .network("Phone"))
        XCTAssertNil(R.activation(mode: .marked, expensive: true, ssid: nil, marked: ["Phone"]))
        XCTAssertEqual(R.activation(mode: .always, expensive: false, ssid: nil, marked: []), .manual)
        XCTAssertNil(R.activation(mode: .off, expensive: true, ssid: "Phone", marked: ["Phone"]))
    }

    func testBlockedSet() {
        let rules = ["a": AppRule(allowed: false, quotaMB: nil), "b": AppRule(allowed: true, quotaMB: 1),
                     "c": AppRule(allowed: true, quotaMB: 5), "proc:x": AppRule(allowed: false, quotaMB: nil)]
        let today = ["b": UsageEntry(name: "B", bytesIn: 900_000, bytesOut: 100_000, active: 1_000_000),
                     "c": UsageEntry(name: "C", bytesIn: 1, bytesOut: 1, active: 2)]
        XCTAssertEqual(Rules.blocked(active: true, rules: rules, today: today), ["a", "b"])
        XCTAssertTrue(Rules.blocked(active: false, rules: rules, today: today).isEmpty)
    }

    func testQuotaCountsOnlyActiveUsage() {
        var log = UsageLog()
        log.add(id: "b", name: "B", bytesIn: 2_000_000, bytesOut: 0, active: false)  // at home
        let rules = ["b": AppRule(allowed: true, quotaMB: 1)]
        XCTAssertTrue(Rules.blocked(active: true, rules: rules, today: log.today()).isEmpty)
        log.add(id: "b", name: "B", bytesIn: 1_000_000, bytesOut: 0, active: true)    // on hotspot
        XCTAssertEqual(Rules.blocked(active: true, rules: rules, today: log.today()), ["b"])
        XCTAssertEqual(log.today()["b"]?.total, 3_000_000)
    }

    func testOldUsageJsonDecodesWithZeroActive() throws {
        let json = #"{"days":{"2026-05-02":{"a":{"name":"A","bytesIn":5,"bytesOut":6}}}}"#
        let log = try JSONDecoder().decode(UsageLog.self, from: Data(json.utf8))
        XCTAssertEqual(log.days["2026-05-02"]?["a"]?.total, 11)
        XCTAssertEqual(log.days["2026-05-02"]?["a"]?.active, 0)
    }

    @MainActor func testModelAppliesOnlyChanges() {
        let saved = UserDefaults.standard.object(forKey: ActivationMode.defaultsKey)
        defer { UserDefaults.standard.set(saved, forKey: ActivationMode.defaultsKey) }
        UserDefaults.standard.set(ActivationMode.auto.rawValue, forKey: ActivationMode.defaultsKey)
        let model = AppModel(log: UsageLog(), rules: ["a": AppRule(allowed: false, quotaMB: nil)])
        var calls: [Set<String>] = []
        model.applyFilter = { b, _, _, _ in calls.append(b) }
        model.reason = nil
        model.recompute()   // mode default: auto, no hotspot -> inactive -> empty set
        model.recompute()
        XCTAssertEqual(calls, [[]])
    }
}

final class LocalizationTests: XCTestCase {
    func testEveryKeyInEveryLanguage() {
        XCTAssertEqual(Lang.allCases.count, 11)
        XCTAssertEqual(Strings.problems(), [])
    }
}
