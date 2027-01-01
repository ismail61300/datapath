import AppKit
import Observation

/// One row of the app list.
struct AppRow: Identifiable, Equatable {
    var id: String
    var name: String
    var today: UsageEntry
    var rule: AppRule
    var overQuota: Bool
}

/// One row of the "Using Now" square: `value` is bytes/s averaged over the window, or today's bytes when `isToday`.
struct TopNowResult: Equatable {
    var items: [(id: String, name: String, value: Double)]
    var isToday: Bool
    static func == (l: Self, r: Self) -> Bool { l.isToday == r.isToday && l.items.map(\.id) == r.items.map(\.id) }
}

extension AppModel {
    nonisolated static let nowWindow: TimeInterval = 30
    /// nettop's sample period (`-s 1` in `UsageMonitor`).
    nonisolated static let sampleInterval: Double = 1

    /// Ranks by bytes over the recent window (stable: ties by name, then id); with no traffic in it, falls back to today's totals.
    nonisolated static func topNow(window: [String: UInt64], today: [String: UInt64], names: [String: String],
                                   limit: Int = 5, seconds: Double = nowWindow) -> TopNowResult {
        func rank(_ m: [String: UInt64], _ scale: Double) -> [(id: String, name: String, value: Double)] {
            let all = m.filter { $0.value > 0 }.map { (id: $0.key, name: names[$0.key] ?? $0.key, value: Double($0.value) / scale) }
            let sorted = all.sorted { l, r in
                l.value != r.value ? l.value > r.value : (l.name != r.name ? l.name < r.name : l.id < r.id)
            }
            return Array(sorted.prefix(limit))
        }
        let live = rank(window, seconds)
        return live.isEmpty ? TopNowResult(items: rank(today, 1), isToday: true) : TopNowResult(items: live, isToday: false)
    }

    func topNow(limit: Int = 5) -> TopNowResult {
        var w: [String: UInt64] = [:]
        for s in recent { for (id, n) in s.bytes { w[id, default: 0] += n } }
        var t: [String: UInt64] = [:]
        var names: [String: String] = [:]
        for r in rows { t[r.id] = r.today.bytesIn + r.today.bytesOut; names[r.id] = r.name }
        return Self.topNow(window: w, today: t, names: names, limit: limit)
    }
}

/// Owns monitoring, usage, rules and the activation decision; pushes the blocked set to the filter.
@MainActor @Observable
final class AppModel {
    static let shared = AppModel()

    let network = NetworkWatcher()
    private(set) var log: UsageLog
    private(set) var profiles: [Profile]
    /// The profile whose rules apply now (schedule > network assignment > selected > default).
    private(set) var profile: Profile
    /// The user's own pick, used when no schedule entry or network assignment overrides it.
    private(set) var selectedProfileID: UUID
    private(set) var networkProfiles: [String: String]
    private(set) var schedule: [ScheduleEntry]
    private(set) var limits: [NetworkLimit]
    /// Schedule entry covering now, if any.
    private(set) var scheduleEntry: ScheduleEntry?
    var reason: ActiveReason?
    private(set) var blocked: Set<String> = []
    /// A full network limit applies here: every non-local flow is dropped.
    private(set) var blockAll = false
    /// Session: starts when DataPath turns active, kept after it turns inactive, reset on the next activation.
    private(set) var sessionStart: Date?
    private(set) var session: [String: UInt64] = [:]
    /// Bytes per second per app id, from the latest batch; empty when no batch arrived for 2 s.
    private(set) var rates: [String: (inn: Double, out: Double)] = [:]
    private(set) var totalRate: (inn: Double, out: Double) = (0, 0)
    /// Bytes per app of each recent batch, pruned to `nowWindow` seconds (ranks "Using Now").
    private(set) var recent: [(at: Date, bytes: [String: UInt64])] = []
    /// Last 60 total rate samples, oldest first.
    private(set) var rateHistory: [(inn: Double, out: Double)] = []

    @ObservationIgnored private let store: UsageStore
    @ObservationIgnored private let monitor = UsageMonitor()
    private(set) var rows: [AppRow] = []
    private(set) var todayTotals: (inn: UInt64, out: UInt64) = (0, 0)
    private(set) var monthTotals: (inn: UInt64, out: UInt64) = (0, 0)
    @ObservationIgnored private var limitUsed: [UUID: UInt64] = [:]
    @ObservationIgnored private var lastApplied: (blocked: Set<String>, watched: Set<String>, blockAll: Bool, watchAll: Bool)?
    @ObservationIgnored private var lastBatchAt: Date?
    @ObservationIgnored private var rateSample: Int?
    @ObservationIgnored private var rateTimer: Timer?
    @ObservationIgnored private var sentAlerts: Set<String>
    @ObservationIgnored private var displayDay = ""
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var dirty = false
    @ObservationIgnored private var stopped = false
    /// nil = the real FilterController; tests and screenshots inject a recorder.
    @ObservationIgnored var applyFilter: (@MainActor (_ blocked: Set<String>, _ watched: Set<String>, _ blockAll: Bool, _ watchAll: Bool) -> Void) = {
        FilterController.shared.apply(blocked: $0, watched: $1, blockAll: $2, watchAll: $3)
    }

    var isActive: Bool { reason != nil }
    /// Rules of the active profile.
    var rules: [String: AppRule] { profile.rules }
    var markedNetworks: [String] { Rules.markedNetworks }

    /// `rules` (tests, screenshots) replaces the stored profiles, schedule and limits with one default profile and nothing else.
    init(log: UsageLog? = nil, rules: [String: AppRule]? = nil, store: UsageStore = UsageStore()) {
        self.store = store
        self.log = log ?? store.load()
        let list = rules.map { [Profile(id: Profile.defaultID, name: "", rules: $0)] } ?? Profiles.load()
        profiles = list
        profile = list[0]
        selectedProfileID = rules == nil ? Profiles.selected() ?? Profile.defaultID : Profile.defaultID
        networkProfiles = rules == nil ? Profiles.networkMap() : [:]
        schedule = rules == nil ? Schedule.load() : []
        limits = rules == nil ? Limits.load() : []
        sentAlerts = Set(UserDefaults.standard.stringArray(forKey: Alerts.sentKey) ?? [])
        profile = effectiveProfile()
        refreshDisplay()
    }

    func start() {
        network.start()
        monitor.onBatch = { [weak self] batch, sample in self?.ingest(batch, sample: sample) }
        monitor.start()
        migrateLegacyProcesses()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        rateTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.decayRates() }
        }
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.recompute() }
        }
        recompute()
    }

    static let rehomeKey = "processRehome1"
    private static var isRenderOrTest: Bool {
        NSClassFromString("XCTestCase") != nil || CommandLine.arguments.contains("--render-screens")
    }

    /// Old `proc:<name>` rows keep showing until the background lookup is done, then fold into groups.
    private func migrateLegacyProcesses() {
        let names = log.legacyProcessNames()
        let rehome = !UserDefaults.standard.bool(forKey: Self.rehomeKey) && !Self.isRenderOrTest
        let others = rehome ? ProcessGroup.otherChildNames(in: log) : []
        guard !names.isEmpty || rehome else { return }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let map = ProcessGroup.resolveLegacy(names: Array(Set(names + others)))
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    var moved = self.log.migrateProcessEntries(group: { map[$0] ?? .other })
                    if rehome {
                        moved = ProcessGroup.rehomeOther(in: &self.log, group: { map[$0] ?? .other }) || moved
                        UserDefaults.standard.set(true, forKey: Self.rehomeKey)
                    }
                    guard moved else { return }
                    self.dirty = true
                    self.refreshDisplay()
                    self.save()
                }
            }
        }
    }

    func stop() {
        stopped = true  // no recompute may re-apply blocks after quit lifted them
        timer?.invalidate()
        rateTimer?.invalidate()
        monitor.stop()
        log.prune()
        store.saveSync(log)
    }

    private func tick() {
        network.refresh()
        if displayDay != UsageLog.dayKey() { refreshDisplay() }
        recompute()
        if dirty { save() }
    }

    func save() {
        log.prune()
        store.save(log)
        dirty = false
    }

    /// Settings > Monitoring > Reset statistics: clears days and networks through the store (queue + flock), not the file.
    func resetStatistics() {
        log = UsageLog()
        dirty = false
        store.save(log)
        refreshDisplay()
        recompute()
    }

    /// `sample`: nettop sample number; batches of one sample add up to one second of speed. nil = a sample of its own.
    func ingest(_ batch: UsageMonitor.Batch, sample: Int? = nil) {
        for b in batch { log.add(id: b.id, name: b.name, bytesIn: b.bytesIn, bytesOut: b.bytesOut, active: isActive) }
        dirty = true
        let d = batch.reduce((UInt64(0), UInt64(0))) { ($0.0 + $1.bytesIn, $0.1 + $1.bytesOut) }
        log.addNetwork(keys: NetKey.keys(ssid: network.ssid, expensive: network.isExpensive), bytes: d.0 + d.1)
        if isActive { for b in batch { session[b.id, default: 0] += b.bytesIn + b.bytesOut } }
        updateRates(batch, sample: sample)
        if displayDay == UsageLog.dayKey() {
            monthTotals = (monthTotals.inn + d.0, monthTotals.out + d.1)
            rebuildRows()
        } else {
            refreshDisplay()
        }
        recompute()
        checkAlerts()
    }

    // MARK: Speed

    private func updateRates(_ batch: UsageMonitor.Batch, sample: Int?) {
        let now = Date()
        // One nettop sample (`-s 1`) = one second, so bytes per sample are bytes per second. Arrival time is
        // no clock: batches can reach main in bursts, which made the speed jump to 4x or drop near 0.
        // A sample split over several pty chunks arrives as several batches: add them up, or the speed is
        // only the last chunk's (150 KB/s once showed as 3 KB/s).
        let dt = Self.sampleInterval
        lastBatchAt = now
        let same = sample != nil && sample == rateSample
        rateSample = sample
        var r: [String: (inn: Double, out: Double)] = same ? rates : [:]
        var t = same ? totalRate : (inn: 0.0, out: 0.0)
        var sums: [String: UInt64] = [:]
        for b in batch {
            sums[b.id, default: 0] += b.bytesIn + b.bytesOut
            let x = (inn: Double(b.bytesIn) / dt, out: Double(b.bytesOut) / dt)
            r[b.id] = (r[b.id].map { $0.inn + x.inn } ?? x.inn, r[b.id].map { $0.out + x.out } ?? x.out)
            t = (t.inn + x.inn, t.out + x.out)
        }
        rates = r
        totalRate = t
        recent.append((now, sums))
        pruneRecent()
        if same, !rateHistory.isEmpty { rateHistory[rateHistory.count - 1] = t } else { pushHistory(t) }
    }

    private func pushHistory(_ s: (inn: Double, out: Double)) {
        rateHistory.append(s)
        if rateHistory.count > 60 { rateHistory.removeFirst(rateHistory.count - 60) }
    }

    private func pruneRecent() {
        let cutoff = Date().addingTimeInterval(-Self.nowWindow)
        if let i = recent.firstIndex(where: { $0.at >= cutoff }) { if i > 0 { recent.removeFirst(i) } } else { recent.removeAll() }
    }

    /// No batch for 2 s: speeds fall to 0. Cheap: does nothing once they are 0.
    private func decayRates() {
        pruneRecent()
        guard !rates.isEmpty || totalRate != (0, 0), let last = lastBatchAt, Date().timeIntervalSince(last) > 2 else { return }
        rates = [:]
        totalRate = (0, 0)
        pushHistory((0, 0))
    }

    // MARK: Profiles, schedule, limits (the UI calls these)

    private func setRules(_ edit: (inout [String: AppRule]) -> Void) {
        guard let i = profiles.firstIndex(where: { $0.id == profile.id }) else { return }
        edit(&profiles[i].rules)
        Profiles.save(profiles)
        rebuildRows()
        recompute()
    }

    func setAllowed(_ allowed: Bool, for id: String) { setRules { $0[id, default: AppRule()].allowed = allowed } }

    func setQuota(_ mb: Int?, for id: String) { setRules { $0[id, default: AppRule()].quotaMB = mb } }

    @discardableResult
    func addProfile(name: String) -> UUID {
        let p = Profile(name: name)
        profiles.append(p)
        Profiles.save(profiles)
        return p.id
    }

    func renameProfile(_ id: UUID, to name: String) {
        guard let i = profiles.firstIndex(where: { $0.id == id }) else { return }
        profiles[i].name = name
        Profiles.save(profiles)
        recompute()
    }

    /// The default profile cannot be deleted. Assignments and schedule entries that used it fall back.
    func deleteProfile(_ id: UUID) {
        guard id != Profile.defaultID else { return }
        profiles.removeAll { $0.id == id }
        Profiles.save(profiles)
        if selectedProfileID == id { selectProfile(Profile.defaultID) }
        let map = networkProfiles.filter { $0.value != id.uuidString }
        if map != networkProfiles { networkProfiles = map; Profiles.saveNetworkMap(map) }
        if schedule.contains(where: { $0.profileID == id }) {
            saveSchedule(schedule.map { var e = $0; if e.profileID == id { e.profileID = nil }; return e })
        }
        rebuildRows()
        recompute()
    }

    func selectProfile(_ id: UUID) {
        guard profiles.contains(where: { $0.id == id }) else { return }
        selectedProfileID = id
        Profiles.saveSelected(id)
        rebuildRows()
        recompute()
    }

    /// `nil` removes the assignment. `network` is "hotspot" or "ssid:<name>" (`NetKey`).
    func assignProfile(_ id: UUID?, toNetwork network: String) {
        networkProfiles[network] = id?.uuidString
        Profiles.saveNetworkMap(networkProfiles)
        rebuildRows()
        recompute()
    }

    func saveSchedule(_ entries: [ScheduleEntry]) {
        schedule = entries
        Schedule.save(entries)
        rebuildRows()
        recompute()
    }

    func saveLimits(_ new: [NetworkLimit]) {
        limits = new
        Limits.save(new)
        recompute()
        checkAlerts()
    }

    /// Bytes counted against the limit in its current period.
    func limitUsage(_ limit: NetworkLimit) -> UInt64 { limitUsed[limit.id] ?? Limits.used(limit, log: log) }

    // MARK: Alerts

    /// Network limits and app quotas: each level once per period. Called after ingest and limit changes.
    private func checkAlerts() {
        guard isActive, Alerts.enabled else { return }
        var sent = sentAlerts
        let now = Date()
        for l in limits where l.enabled {
            let used = limitUsage(l)
            guard let level = Alerts.level(used: used, bytes: l.bytes, warnPercent: l.warnPercent),
                  Alerts.mark(id: l.id.uuidString, period: l.period.key(containing: now), level: level, in: &sent) else { continue }
            let args = [L.bytes(used), L.bytes(l.bytes)]
            Alerts.post(title: L(level == .full ? .alertLimitFullTitle : .alertLimitWarnTitle),
                        body: L(level == .full ? .alertLimitFullBody : .alertLimitWarnBody, args[0], args[1]))
        }
        let day = UsageLog.dayKey()
        for (id, e) in log.today() {
            guard let mb = rules[id]?.quotaMB,
                  let level = Alerts.level(used: e.active, bytes: UInt64(mb) * 1_000_000, warnPercent: 80),
                  Alerts.mark(id: "app:" + id, period: day, level: level, in: &sent) else { continue }
            let args = [L.bytes(e.active), L.bytes(UInt64(mb) * 1_000_000)]
            Alerts.post(title: L(level == .full ? .alertQuotaFullTitle : .alertQuotaWarnTitle, e.name),
                        body: L(level == .full ? .alertQuotaFullBody : .alertQuotaWarnBody, args[0], args[1]))
        }
        if sent != sentAlerts {
            sentAlerts = sent
            UserDefaults.standard.set(Array(sent), forKey: Alerts.sentKey)
        }
    }

    func recompute() {
        guard !stopped else { return }
        let entry = Schedule.activeEntry(entries: schedule, at: Date())
        if entry != scheduleEntry { scheduleEntry = entry }
        let newReason = Rules.activation(mode: .current, expensive: network.isExpensive, ssid: network.ssid,
                                         marked: Rules.markedNetworks, schedule: entry)
        if newReason != reason {
            if reason == nil { sessionStart = Date(); session = [:] }
            reason = newReason
        }
        let newProfile = effectiveProfile()
        if newProfile != profile { profile = newProfile; rebuildRows() }
        let newBlocked = Rules.blocked(active: isActive, rules: profile.rules, today: log.today())
        if newBlocked != blocked { blocked = newBlocked }
        // One 62-day scan per limit per recompute; checkAlerts and the sheet reuse it.
        limitUsed = Dictionary(limits.map { ($0.id, Limits.used($0, log: log)) }, uniquingKeysWith: { a, _ in a })
        let newBlockAll = Limits.blockAll(limits: limits, log: log, active: isActive, ssid: network.ssid, expensive: network.isExpensive,
                                          usage: { self.limitUsed[$0.id] ?? 0 })
        if newBlockAll != blockAll { blockAll = newBlockAll }
        let watched = Rules.watched(rules: profile.rules)
        let watchAll = isActive   // every flow gets the data verdict, so a later block also cuts open connections
        if lastApplied?.blocked != newBlocked || lastApplied?.watched != watched
            || lastApplied?.blockAll != newBlockAll || lastApplied?.watchAll != watchAll {
            lastApplied = (newBlocked, watched, newBlockAll, watchAll)
            applyFilter(newBlocked, watched, newBlockAll, watchAll)
        }
    }

    private func effectiveProfile() -> Profile {
        Profiles.effective(profiles: profiles, selected: selectedProfileID, networkMap: networkProfiles, ssid: network.ssid,
                           expensive: network.isExpensive, scheduleProfile: scheduleEntry?.profileID)
    }

    // MARK: Display (cached; rebuilt on ingest, rule change and day change)

    /// Month totals need the whole log: only here and on a day change; ingest adds to them.
    private func refreshDisplay() {
        displayDay = UsageLog.dayKey()
        monthTotals = log.month().values.reduce((0, 0)) { ($0.0 + $1.bytesIn, $0.1 + $1.bytesOut) }
        rebuildRows()
    }

    /// Today's apps by usage, plus apps with rules that have not used the network yet today.
    private func rebuildRows() {
        let today = log.today()
        todayTotals = today.values.reduce((0, 0)) { ($0.0 + $1.bytesIn, $0.1 + $1.bytesOut) }
        var ids = Set(today.keys)
        ids.formUnion(rules.keys.filter { rules[$0] != AppRule() })
        rows = ids.map { id in
            let e = today[id] ?? UsageEntry(name: lastName(of: id) ?? id)
            let rule = rules[id] ?? AppRule()
            let over = rule.quotaMB.map { e.active >= UInt64($0) * 1_000_000 } ?? false
            return AppRow(id: id, name: e.name, today: e, rule: rule, overQuota: over)
        }.sorted { ($0.today.total, $1.name) > ($1.today.total, $0.name) }
    }

    private func lastName(of id: String) -> String? {
        log.days.keys.sorted(by: >).lazy.compactMap { self.log.days[$0]?[id]?.name }.first
    }
}
