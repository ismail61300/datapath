import AppKit
import Darwin

struct AppIdentity: Equatable {
    static let processPrefix = "proc:"
    var id: String
    var name: String
}

/// Maps a pid to the app it belongs to: the responsible process (what the filter blocks by), the running app
/// itself or the nearest ancestor that is one, each lifted to the outermost enclosing .app; else a group by name.
final class IdentityResolver {
    private var cache: [Int32: AppIdentity] = [:]

    /// libsystem exports it but no header declares it (same lookup as the filter); nil when missing.
    private static let responsiblePid: (@convention(c) (pid_t) -> pid_t)? = {
        guard let sym = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid") else { return nil } // RTLD_DEFAULT
        return unsafeBitCast(sym, to: (@convention(c) (pid_t) -> pid_t).self)
    }()

    func resolve(pid: Int32, name: String) -> AppIdentity {
        if let hit = cache[pid] { return hit }
        var identity = AppIdentity(id: ProcessGroup.classify(pid: pid).id, name: name)  // unowned: group, name = the child
        if let resp = Self.responsiblePid?(pid), resp > 1, resp != pid, let own = Self.appIdentity(of: resp, fallback: name) {
            identity = own
        } else {
            var current = pid
            for _ in 0..<8 {
                if let own = Self.appIdentity(of: current, fallback: name) { identity = own; break }
                guard let parent = Self.parent(of: current), parent > 1 else { break }
                current = parent
            }
        }
        if ProcessGroup.of(id: identity.id) != nil, let ext = Self.extensionOwner(pid: pid) { identity = ext }
        cache[pid] = identity
        return identity
    }

    private static func appIdentity(of pid: Int32, fallback: String) -> AppIdentity? {
        guard let app = NSRunningApplication(processIdentifier: pid), let id = app.bundleIdentifier else { return nil }
        if let url = app.bundleURL, let outer = outerApp(path: url.path), let bundle = Bundle(url: URL(fileURLWithPath: outer)),
           let outerId = bundle.bundleIdentifier {
            let name = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
                ?? FileManager.default.displayName(atPath: outer).replacingOccurrences(of: ".app", with: "")
            return AppIdentity(id: outerId, name: name)
        }
        return AppIdentity(id: id, name: app.localizedName ?? fallback)
    }

    /// A system extension runs outside its app: map `…/X.systemextension/…` to an installed app whose bundle ID is a prefix of the extension's.
    static func extensionOwner(pid: Int32) -> AppIdentity? {
        guard let path = ProcessGroup.path(of: pid), let r = path.range(of: ".systemextension/"),
              let id = Bundle(path: String(path[..<r.lowerBound]) + ".systemextension")?.bundleIdentifier else { return nil }
        var parts = id.split(separator: ".").map(String.init)
        while parts.count > 2 {
            parts.removeLast()
            let candidate = parts.joined(separator: ".")
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: candidate), let b = Bundle(url: url) {
                let name = b.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                    ?? b.object(forInfoDictionaryKey: "CFBundleName") as? String ?? url.deletingPathExtension().lastPathComponent
                return AppIdentity(id: candidate, name: name)
            }
        }
        return nil
    }

    /// The outermost `.app` path when `path` is a bundle nested inside another app (helper app, XPC, appex), else nil.
    static func outerApp(path: String) -> String? {
        let parts = path.split(separator: "/", omittingEmptySubsequences: true)
        guard let i = parts.firstIndex(where: { $0.hasSuffix(".app") }), i < parts.count - 1 else { return nil }
        return "/" + parts[0...i].joined(separator: "/")
    }

    func forget(_ pids: [Int32]) { for pid in pids { cache[pid] = nil } }

    static func parent(of pid: Int32) -> Int32? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        return Int32(info.pbi_ppid)
    }
}
