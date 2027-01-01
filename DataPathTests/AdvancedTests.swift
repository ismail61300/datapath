import XCTest
@testable import DataPath

private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0, _ cal: Calendar = .current) -> Date {
    cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}

final class ProfileTests: XCTestCase {
    func testLegacyRulesMigrateToDefaultProfile() throws {
        let d = UserDefaults(suiteName: UUID().uuidString)!
        d.set(try JSONEncoder().encode(["a": AppRule(allowed: false, quotaMB: 5)]), forKey: Rules.defaultsKey)
        let list = Profiles.load(d)
        XCTAssertEqual(list.count, 1)
        XCTAssertEqual(list[0].id, Profile.defaultID)
        XCTAssertEqual(list[0].rules["a"], AppRule(allowed: false, quotaMB: 5))
        XCTAssertEqual(Profiles.load(d), list)   // stored now, stable
        XCTAssertTrue(Profiles.load(UserDefaults(suiteName: UUID().uuidString)!)[0].rules.isEmpty)
    }

    func testEffectiveOrder() {
        let def = Profile(id: Profile.defaultID, name: "")
        let work = Profile(name: "Work"), home = Profile(name: "Home"), hot = Profile(name: "Hot"), sched = Profile(name: "Sched")
        let all = [def, work, home, hot, sched]
        let map = [NetKey.ssid("Office"): work.id.uuidString, NetKey.hotspot: hot.id.uuidString]
        func eff(selected: UUID? = home.id, ssid: String? = nil, expensive: Bool = false, sched: UUID? = nil, map: [String: String] = map) -> UUID {
            Profiles.effective(profiles: all, selected: selected, networkMap: map, ssid: ssid, expensive: expensive, scheduleProfile: sched).id
        }
        XCTAssertEqual(eff(ssid: "Office", expensive: true, sched: sched.id), sched.id)
        XCTAssertEqual(eff(ssid: "Office", expensive: true), work.id)
        XCTAssertEqual(eff(ssid: "Cafe", expensive: true), hot.id)
        XCTAssertEqual(eff(ssid: "Cafe"), home.id)                 // hotspot assignment needs an expensive path
        XCTAssertEqual(eff(selected: nil), Profile.defaultID)
        XCTAssertEqual(eff(selected: UUID()), Profile.defaultID)   // deleted selection
        XCTAssertEqual(eff(ssid: "Office", map: [NetKey.ssid("Office"): UUID().uuidString]), home.id)   // deleted assignment ignored
    }
}

final class ScheduleTests: XCTestCase {
    var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = .gmt; return c }
    // 2026-05-04 is a Monday (weekday 2)
    func at(_ d: Int, _ h: Int, _ m: Int = 0) -> Date { date(2026, 5, d, h, m, cal) }

    func testSameDayRange() {
        let e = ScheduleEntry(weekdays: [2], start: 9 * 60, end: 17 * 60)
        XCTAssertNil(Schedule.activeEntry(entries: [e], at: at(4, 8, 59), calendar: cal))
        XCTAssertNotNil(Schedule.activeEntry(entries: [e], at: at(4, 9), calendar: cal))
        XCTAssertNil(Schedule.activeEntry(entries: [e], at: at(4, 17), calendar: cal))   // end exclusive
        XCTAssertNil(Schedule.activeEntry(entries: [e], at: at(5, 10), calendar: cal))   // Tuesday not selected
    }

    func testOvernightRangeBelongsToStartDay() {
        let e = ScheduleEntry(weekdays: [2], start: 22 * 60, end: 6 * 60)   // Monday 22:00 -> Tuesday 06:00
        XCTAssertNotNil(Schedule.activeEntry(entries: [e], at: at(4, 23), calendar: cal))
        XCTAssertNotNil(Schedule.activeEntry(entries: [e], at: at(5, 5, 59), calendar: cal))
        XCTAssertNil(Schedule.activeEntry(entries: [e], at: at(5, 6), calendar: cal))
        XCTAssertNil(Schedule.activeEntry(entries: [e], at: at(4, 5), calendar: cal))    // Monday early morning is Sunday's night
        XCTAssertNil(Schedule.activeEntry(entries: [e], at: at(5, 23), calendar: cal))
        let sunday = ScheduleEntry(weekdays: [1], start: 22 * 60, end: 6 * 60)           // Sunday night into Monday
        XCTAssertNotNil(Schedule.activeEntry(entries: [sunday], at: at(4, 1), calendar: cal))
    }

    func testDisabledSkippedFirstMatchWinsAndOverridesMode() {
        var off = ScheduleEntry(weekdays: [2], start: 0, end: 600, action: .off)
        var on = ScheduleEntry(weekdays: [2], start: 0, end: 600, action: .on)
        off.enabled = false
        XCTAssertEqual(Schedule.activeEntry(entries: [off, on], at: at(4, 1), calendar: cal)?.id, on.id)
        on.action = .off
        let hit = Schedule.activeEntry(entries: [on], at: at(4, 1), calendar: cal)
        XCTAssertNil(Rules.activation(mode: .always, expensive: true, ssid: nil, marked: [], schedule: hit))   // off beats always
        on.action = .on
        XCTAssertEqual(Rules.activation(mode: .off, expensive: false, ssid: nil, marked: [], schedule: on), .scheduled)
        XCTAssertEqual(Rules.activation(mode: .always, expensive: false, ssid: nil, marked: [], schedule: nil), .manual)
    }
}

final class NetworkUsageTests: XCTestCase {
    func testNetworkKeys() {
        XCTAssertEqual(NetKey.keys(ssid: "Phone", expensive: true), ["ssid:Phone", "hotspot"])
        XCTAssertEqual(NetKey.keys(ssid: nil, expensive: true), ["hotspot"])
        XCTAssertEqual(NetKey.keys(ssid: "Home", expensive: false), ["ssid:Home"])
    }

    func testRecordAndOldJson() throws {
        var log = UsageLog()
        log.addNetwork(keys: ["ssid:P", "hotspot"], bytes: 10, on: "2026-05-04")
        log.addNetwork(keys: ["hotspot"], bytes: 5, on: "2026-05-04")
        XCTAssertEqual(log.networks["2026-05-04"], ["ssid:P": 10, "hotspot": 15])
        XCTAssertEqual(try JSONDecoder().decode(UsageLog.self, from: JSONEncoder().encode(log)), log)
        let old = try JSONDecoder().decode(UsageLog.self, from: Data(#"{"days":{"2026-05-02":{"a":{"name":"A","bytesIn":5}}}}"#.utf8))
        XCTAssertTrue(old.networks.isEmpty)
        XCTAssertEqual(old.days["2026-05-02"]?["a"]?.bytesIn, 5)
        log.prune(keeping: 0)
        XCTAssertTrue(log.networks.isEmpty)
    }

    func testPeriodRanges() {
        var cal = Calendar(identifier: .gregorian)
        cal.firstWeekday = 2   // Monday
        let wed = date(2026, 5, 6, 12, 0, cal)
        let w = Period.week.range(containing: wed, calendar: cal)
        XCTAssertEqual(UsageLog.dayKey(w.from, calendar: cal), "2026-05-04")
        XCTAssertEqual(UsageLog.dayKey(w.to, calendar: cal), "2026-05-10")
        let m = Period.month.range(containing: wed, calendar: cal)
        XCTAssertEqual(UsageLog.dayKey(m.from, calendar: cal), "2026-05-01")
        XCTAssertEqual(UsageLog.dayKey(m.to, calendar: cal), "2026-05-31")

        var log = UsageLog()
        log.add(id: "a", name: "A", bytesIn: 1, bytesOut: 1, on: "2026-05-03")   // Sunday, previous week (Monday start)
        log.add(id: "a", name: "A", bytesIn: 10, bytesOut: 0, active: true, on: "2026-05-04")
        log.add(id: "a", name: "A", bytesIn: 100, bytesOut: 0, on: "2026-05-10")
        log.add(id: "a", name: "A", bytesIn: 1000, bytesOut: 0, on: "2026-05-11")
        XCTAssertEqual(log.entries(in: .week, containing: wed, calendar: cal)["a"]?.total, 110)
        XCTAssertEqual(log.entries(in: .week, containing: wed, calendar: cal)["a"]?.active, 10)
        XCTAssertEqual(log.entries(in: .month, containing: wed, calendar: cal)["a"]?.total, 1112)
        XCTAssertEqual(log.entries(in: .day, containing: date(2026, 5, 4, 23, 59, cal), calendar: cal)["a"]?.total, 10)
        cal.firstWeekday = 1
        XCTAssertEqual(Period.week.key(containing: wed, calendar: cal), "2026-05-03")
    }
}

final class LimitTests: XCTestCase {
    let cal = Calendar(identifier: .gregorian)
    var now: Date { date(2026, 5, 6, 12, 0, cal) }

    func testUsageAndBlockAll() {
        var log = UsageLog()
        log.add(id: "a", name: "A", bytesIn: 3_000_000, bytesOut: 0, active: true, on: "2026-05-04")
        log.add(id: "a", name: "A", bytesIn: 9_000_000, bytesOut: 0, active: false, on: "2026-05-05")   // not active: ignored by "active"
        log.addNetwork(keys: ["hotspot", "ssid:P"], bytes: 3_000_000, on: "2026-05-04")
        log.addNetwork(keys: ["ssid:Home"], bytes: 9_000_000, on: "2026-05-05")
        let act = NetworkLimit(scope: "active", period: .month, mb: 3)
        let hot = NetworkLimit(scope: "hotspot", period: .month, mb: 4)
        let home = NetworkLimit(scope: "ssid:Home", period: .month, mb: 9)
        XCTAssertEqual(Limits.used(act, log: log, now: now, calendar: cal), 3_000_000)
        XCTAssertEqual(Limits.used(hot, log: log, now: now, calendar: cal), 3_000_000)
        XCTAssertEqual(Limits.used(NetworkLimit(scope: "active", period: .day, mb: 1), log: log, now: now, calendar: cal), 0)
        func block(_ l: [NetworkLimit], active: Bool = true, ssid: String? = nil, exp: Bool = false) -> Bool {
            Limits.blockAll(limits: l, log: log, active: active, ssid: ssid, expensive: exp, now: now, calendar: cal)
        }
        XCTAssertTrue(block([act]))
        XCTAssertFalse(block([act], active: false))
        XCTAssertFalse(block([hot], exp: true))                      // 3 MB of 4
        XCTAssertTrue(block([NetworkLimit(scope: "hotspot", mb: 3)], exp: true))
        XCTAssertFalse(block([NetworkLimit(scope: "hotspot", mb: 3)], exp: false))   // full, but not on the hotspot
        XCTAssertTrue(block([home], ssid: "Home"))
        XCTAssertFalse(block([home], ssid: "Other"))
        var off = act; off.enabled = false
        XCTAssertFalse(block([off]))
    }
}

final class AlertTests: XCTestCase {
    func testLevels() {
        XCTAssertNil(Alerts.level(used: 79, bytes: 100, warnPercent: 80))
        XCTAssertEqual(Alerts.level(used: 80, bytes: 100, warnPercent: 80), .warn)
        XCTAssertEqual(Alerts.level(used: 100, bytes: 100, warnPercent: 80), .full)
        XCTAssertNil(Alerts.level(used: 5, bytes: 0, warnPercent: 80))
    }

    func testOncePerPeriodAndPrune() {
        var sent = Set<String>()
        XCTAssertTrue(Alerts.mark(id: "L", period: "2026-05-01", level: .warn, in: &sent))
        XCTAssertFalse(Alerts.mark(id: "L", period: "2026-05-01", level: .warn, in: &sent))
        XCTAssertTrue(Alerts.mark(id: "L", period: "2026-05-01", level: .full, in: &sent))
        XCTAssertTrue(Alerts.mark(id: "M", period: "2026-05-01", level: .warn, in: &sent))
        XCTAssertTrue(Alerts.mark(id: "L", period: "2026-06-01", level: .warn, in: &sent))   // new period: sent again, old L records dropped
        XCTAssertEqual(sent, ["L|2026-06-01|warn", "M|2026-05-01|warn"])
        XCTAssertEqual(Alerts.key(id: "L", period: "p", level: .full), "L|p|full")
    }
}

@MainActor
final class AdvancedModelTests: XCTestCase {
    func testFilterGetsBlockAllAndWatchAllOnChange() {
        let model = AppModel(log: UsageLog(), rules: [:])
        var calls: [[Bool]] = []
        model.applyFilter = { _, _, ba, wa in calls.append([ba, wa]) }
        model.reason = nil
        model.recompute(); model.recompute()
        XCTAssertEqual(calls, [[false, model.isActive]])   // watchAll follows active
        XCTAssertEqual(model.profile.id, Profile.defaultID)
        XCTAssertTrue(model.rates.isEmpty)
    }

    /// Batches that reach main in a burst still mean one second each: speed = bytes per batch.
    func testSpeedIsPerSampleNotPerArrival() {
        let model = AppModel(log: UsageLog(), rules: [:])
        model.applyFilter = { _, _, _, _ in }
        for _ in 0..<4 { model.ingest([(id: "a", name: "a", bytesIn: 2_000_000, bytesOut: 1000)]) }
        XCTAssertEqual(model.totalRate.inn, 2_000_000)
        XCTAssertEqual(model.totalRate.out, 1000)
    }

    /// One nettop sample split over pty chunks arrives as several batches: their bytes add up.
    func testSpeedAddsBatchesOfOneSample() {
        let model = AppModel(log: UsageLog(), rules: [:])
        model.applyFilter = { _, _, _, _ in }
        model.ingest([(id: "a", name: "a", bytesIn: 150_000, bytesOut: 0)], sample: 7)
        model.ingest([(id: "b", name: "b", bytesIn: 3000, bytesOut: 0)], sample: 7)
        XCTAssertEqual(model.totalRate.inn, 153_000)
        XCTAssertEqual(model.rates["a"]?.inn, 150_000)
        XCTAssertEqual(model.rateHistory.last?.inn, 153_000)
        model.ingest([(id: "b", name: "b", bytesIn: 3000, bytesOut: 0)], sample: 8)
        XCTAssertEqual(model.totalRate.inn, 3000)
        XCTAssertNil(model.rates["a"])
    }
}

final class TopNowTests: XCTestCase {
    func testWindowRankingLimitAndStableTies() {
        let w: [String: UInt64] = ["a": 30, "b": 300, "c": 0, "d": 90, "e": 90, "f": 90]
        let r = AppModel.topNow(window: w, today: ["z": 1], names: ["b": "Bee", "d": "Zed", "e": "Ant", "f": "Ant"], limit: 4, seconds: 30)
        XCTAssertFalse(r.isToday)
        XCTAssertEqual(r.items.map(\.id), ["b", "e", "f", "d"]) // ties: name, then id
        XCTAssertEqual(r.items[0].name, "Bee")
        XCTAssertEqual(r.items[0].value, 10, accuracy: 0.001) // average rate over the window
        XCTAssertFalse(AppModel.topNow(window: w, today: [:], names: [:], limit: 9).items.contains { $0.id == "c" })
    }

    func testTodayFallback() {
        let r = AppModel.topNow(window: [:], today: ["a": 5, "b": 50, "c": 0], names: [:], limit: 5)
        XCTAssertTrue(r.isToday)
        XCTAssertEqual(r.items.map(\.id), ["b", "a"])
        XCTAssertEqual(r.items[0].value, 50)
        let none = AppModel.topNow(window: [:], today: [:], names: [:])
        XCTAssertTrue(none.items.isEmpty)
    }
}

final class IdentityPathTests: XCTestCase {
    func testOuterApp() {
        XCTAssertEqual(IdentityResolver.outerApp(path: "/Applications/Spark.app/Contents/Frameworks/Helper.app"), "/Applications/Spark.app")
        XCTAssertEqual(IdentityResolver.outerApp(path: "/Applications/Gemini.app/Contents/XPCServices/Net.xpc"), "/Applications/Gemini.app")
        XCTAssertNil(IdentityResolver.outerApp(path: "/Applications/Safari.app"))
        XCTAssertNil(IdentityResolver.outerApp(path: "/System/Library/Frameworks/WebKit.framework/Versions/A/XPCServices/com.apple.WebKit.Networking.xpc"))
    }
}
