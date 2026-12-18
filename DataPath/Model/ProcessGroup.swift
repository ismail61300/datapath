import Darwin
import Foundation
import Security

/// Where traffic of a process without an owning app goes. Decided at runtime from the executable's path and
/// signature, never from a list of names. The original process names stay as children of the group's entry.
enum ProcessGroup: String, CaseIterable {
    case system = "group:system", cli = "group:cli", other = "group:other"

    var id: String { rawValue }
    /// Stored as the entry name; shown through `AppIdentity.display` (localized).
    var englishName: String {
        switch self { case .system: "macOS Services"; case .cli: "Command-Line Tools"; case .other: "Other" }
    }
    var symbol: String {
        switch self { case .system: "gearshape.2.fill"; case .cli: "terminal.fill"; case .other: "questionmark.app" }
    }
    var key: K {
        switch self { case .system: .groupSystem; case .cli: .groupCLI; case .other: .groupOther }
    }
    static func of(id: String) -> ProcessGroup? { ProcessGroup(rawValue: id) }

    static let systemRoots = ["/System/", "/usr/libexec/", "/usr/sbin/", "/sbin/", "/usr/bin/"]

    /// Pure rule. Apple-signed under an OS directory = macOS Services; any other executable that is not inside
    /// an .app = command-line tool; unreadable path or a stray bundle executable = other.
    static func classify(path: String?, isApple: Bool) -> ProcessGroup {
        guard let path, !path.isEmpty else { return .other }
        let inApp = path.contains(".app/")
        // Apple-signed anywhere outside an .app is an OS service (/Library/Developer/PrivateFrameworks too); inside one only under /System.
        if isApple && (!inApp || path.hasPrefix("/System/")) { return .system }
        return inApp || path.contains(".systemextension/") ? .other : .cli
    }

    static func path(of pid: Int32) -> String? {
        var buf = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        return proc_pidpath(pid, &buf, UInt32(buf.count)) > 0 ? String(cString: buf) : nil
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var appleCache: [String: Bool] = [:]

    /// "anchor apple" without hashing the file (static, cached by path).
    static func isApple(path: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        if let hit = appleCache[path] { return hit }
        var code: SecStaticCode?
        var req: SecRequirement?
        var ok = false
        if SecStaticCodeCreateWithPath(URL(fileURLWithPath: path) as CFURL, [], &code) == errSecSuccess, let code,
           SecRequirementCreateWithString("anchor apple" as CFString, [], &req) == errSecSuccess, let req {
            let flags = SecCSFlags(rawValue: kSecCSDoNotValidateExecutable | kSecCSDoNotValidateResources)
            ok = SecStaticCodeCheckValidity(code, flags, req) == errSecSuccess
        }
        appleCache[path] = ok
        return ok
    }

    static func classify(pid: Int32) -> ProcessGroup {
        guard let p = path(of: pid) else { return .other }
        return classify(path: p, isApple: isApple(path: p))
    }

    /// (path, name) of every running process with a readable path; migration matches old names against these.
    static func runningPaths() -> [String: String] {
        var pids = [Int32](repeating: 0, count: 4096)
        let n = Int(proc_listallpids(&pids, Int32(pids.count * 4)))
        var out: [String: String] = [:]
        for pid in pids.prefix(max(n, 0)) where pid > 1 {
            if let p = path(of: pid) { let name = (p as NSString).lastPathComponent; if out[name] == nil { out[name] = p } }
        }
        return out
    }

    /// Migration of old `proc:<name>` entries: find a binary with that name on disk now. Shallow standard dirs plus
    /// the system frameworks (depth-limited); nettop cuts names at ~15 chars, so a long name also matches by prefix.
    final class BinaryIndex {
        private var paths: [String: String] = [:]
        /// Launchd plists whose daemons live in the OS: executable basename and Label -> program path.
        static let launchdDirs = ["/System/Library/LaunchDaemons", "/System/Library/LaunchAgents",
                                  "/Library/Apple/System/Library/LaunchDaemons", "/Library/Apple/System/Library/LaunchAgents"]
        /// shortcut: depth and entry caps bound the walk; raise them if a deeper daemon is ever missed.
        static let maxDepth = 9
        static let maxVisited = 400_000

        init(dirs: [String]? = nil, deepDirs: [String]? = nil, launchd: [String]? = nil, running: [String: String] = [:]) {
            let fm = FileManager.default
            paths = running
            for d in launchd ?? Self.launchdDirs {
                for f in (try? fm.contentsOfDirectory(atPath: d)) ?? [] where f.hasSuffix(".plist") {
                    guard let data = fm.contents(atPath: d + "/" + f),
                          let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { continue }
                    let program = plist["Program"] as? String ?? (plist["ProgramArguments"] as? [String])?.first
                    guard let program, program.hasPrefix("/") else { continue }
                    let base = (program as NSString).lastPathComponent
                    if paths[base] == nil { paths[base] = program }
                    if let label = plist["Label"] as? String, paths[label] == nil { paths[label] = program }
                }
            }
            let home = NSHomeDirectory()
            // Apple dirs first: they win on duplicates.
            for d in dirs ?? ["/usr/libexec", "/usr/sbin", "/sbin", "/System/Library/CoreServices", "/usr/bin",
                              "/opt/homebrew/bin", "/opt/homebrew/sbin", "/usr/local/bin", "/usr/local/sbin", home + "/.local/bin"] {
                for n in (try? fm.contentsOfDirectory(atPath: d)) ?? [] where paths[n] == nil { paths[n] = d + "/" + n }
            }
            for d in deepDirs ?? ["/System/Library/PrivateFrameworks", "/System/Library/Frameworks", "/System/Library/CoreServices",
                                        "/Library/Apple", "/Library/Developer/PrivateFrameworks"] {
                guard let e = fm.enumerator(atPath: d) else { continue }
                var visited = 0
                while let rel = e.nextObject() as? String {
                    visited += 1
                    if visited > Self.maxVisited { break }
                    if e.level > Self.maxDepth { e.skipDescendants(); continue }
                    let n = (rel as NSString).lastPathComponent
                    guard paths[n] == nil, !n.hasSuffix(".dylib"), (e.fileAttributes?[.type] as? FileAttributeType) == .typeRegular,
                          fm.isExecutableFile(atPath: d + "/" + rel) else { continue }
                    paths[n] = d + "/" + rel
                }
            }
        }
        func path(for name: String) -> String? {
            if let p = paths[name] { return p }
            return name.count >= 14 ? paths.sorted { $0.key < $1.key }.first { $0.key.hasPrefix(name) }?.value : nil
        }
    }

    static func lookup(name: String, index: BinaryIndex, isApple: (String) -> Bool = { isApple(path: $0) }) -> ProcessGroup {
        if name.hasPrefix("com.apple.") { return .system }
        guard let p = index.path(for: name) else { return .other }
        return classify(path: p, isApple: isApple(p))
    }

    /// One-time re-home: `group:other` children that now classify as system/cli move to that group, taking their
    /// share of the group's in/out/active (children only hold totals). Returns whether anything moved.
    @discardableResult
    static func rehomeOther(in log: inout UsageLog, group: (String) -> ProcessGroup) -> Bool {
        var changed = false
        var cache: [String: ProcessGroup] = [:]
        for day in log.days.keys {
            guard var other = log.days[day]?[ProcessGroup.other.id], !other.children.isEmpty else { continue }
            let sum = other.children.values.reduce(0, +)
            guard sum > 0 else { continue }
            let (oIn, oOut, oAct) = (Double(other.bytesIn), Double(other.bytesOut), Double(other.active))
            for (name, bytes) in other.children.sorted(by: { $0.key < $1.key }) {
                let g = cache[name] ?? group(name)
                cache[name] = g
                guard g != .other else { continue }
                let share = Double(bytes) / Double(sum)
                let mv = (inn: min(UInt64(oIn * share), other.bytesIn), out: min(UInt64(oOut * share), other.bytesOut),
                          act: min(UInt64(oAct * share), other.active))
                var t = log.days[day]?[g.id] ?? UsageEntry(name: g.englishName)
                t.name = g.englishName
                t.bytesIn += mv.inn; t.bytesOut += mv.out; t.active += mv.act
                t.children[name, default: 0] += bytes
                log.days[day]?[g.id] = t
                other.bytesIn -= mv.inn; other.bytesOut -= mv.out; other.active -= mv.act
                other.children[name] = nil
                changed = true
            }
            if other.children.isEmpty && other.total == 0 { log.days[day]?[ProcessGroup.other.id] = nil }
            else { log.days[day]?[ProcessGroup.other.id] = other }
        }
        return changed
    }

    /// Off-main work of the migration: one group per old process name (running processes, standard dirs, frameworks).
    static func resolveLegacy(names: [String]) -> [String: ProcessGroup] {
        let index = BinaryIndex(running: runningPaths())
        return Dictionary(uniqueKeysWithValues: names.map { ($0, lookup(name: $0, index: index)) })
    }

    /// Names of the children kept in `group:other` entries.
    static func otherChildNames(in log: UsageLog) -> [String] {
        Set(log.days.values.flatMap { $0[ProcessGroup.other.id]?.children.keys.map { $0 } ?? [] }).sorted()
    }
}

extension AppIdentity {
    /// Group or legacy `proc:` rows: no bundle ID, so never blocked or limited.
    static func isUnowned(_ id: String) -> Bool { id.hasPrefix(processPrefix) || ProcessGroup.of(id: id) != nil }

    /// Name for display: groups are localized, everything else as stored.
    @MainActor static func display(id: String, name: String) -> String {
        ProcessGroup.of(id: id).map { L($0.key) } ?? name
    }
}

extension UsageEntry {
    /// "nsurlsessiond, cloudd, geod": the group's busiest processes.
    func topChildren(_ n: Int = 3) -> String {
        children.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(n).map(\.key).joined(separator: ", ")
    }
}

extension UsageLog {
    /// Names of old `proc:<name>` entries still in the log.
    func legacyProcessNames() -> [String] {
        Set(days.values.flatMap { $0.keys }.filter { $0.hasPrefix(AppIdentity.processPrefix) }
            .map { String($0.dropFirst(AppIdentity.processPrefix.count)) }).sorted()
    }

    /// Folds `proc:<name>` entries into groups. Idempotent; returns whether anything changed.
    @discardableResult
    mutating func migrateProcessEntries(group: (String) -> ProcessGroup) -> Bool {
        var changed = false
        var cache: [String: ProcessGroup] = [:]
        for day in days.keys {
            for (id, e) in days[day] ?? [:] where id.hasPrefix(AppIdentity.processPrefix) {
                let name = String(id.dropFirst(AppIdentity.processPrefix.count))
                let g = cache[name] ?? group(name)
                cache[name] = g
                var m = days[day]?[g.id] ?? UsageEntry(name: g.englishName)
                m.name = g.englishName
                m.bytesIn += e.bytesIn
                m.bytesOut += e.bytesOut
                m.active += e.active
                m.children[name, default: 0] += e.total
                days[day]?[g.id] = m
                days[day]?[id] = nil
                changed = true
            }
        }
        return changed
    }
}
