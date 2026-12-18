import XCTest
@testable import DataPath

final class ProcessGroupTests: XCTestCase {
    func testClassify() {
        XCTAssertEqual(ProcessGroup.classify(path: "/usr/libexec/nsurlsessiond", isApple: true), .system)
        XCTAssertEqual(ProcessGroup.classify(path: "/System/Library/PrivateFrameworks/X.framework/Support/cloudd", isApple: true), .system)
        XCTAssertEqual(ProcessGroup.classify(path: "/usr/bin/curl", isApple: true), .system)
        XCTAssertEqual(ProcessGroup.classify(path: "/Library/Developer/PrivateFrameworks/X/Support/CoreDeviceService", isApple: true), .system)
        XCTAssertEqual(ProcessGroup.classify(path: "/Library/SystemExtensions/1/a.systemextension/Contents/MacOS/a", isApple: false), .other)
        XCTAssertEqual(ProcessGroup.classify(path: "/usr/libexec/evil", isApple: false), .cli)
        XCTAssertEqual(ProcessGroup.classify(path: "/opt/homebrew/bin/python3", isApple: false), .cli)
        XCTAssertEqual(ProcessGroup.classify(path: "/Users/x/bin/tool", isApple: false), .cli)
        XCTAssertEqual(ProcessGroup.classify(path: "/Applications/Foo.app/Contents/MacOS/foo", isApple: false), .other)
        XCTAssertEqual(ProcessGroup.classify(path: nil, isApple: false), .other)
    }

    func testGroupAddKeepsChildrenAndOldFilesDecode() throws {
        var log = UsageLog()
        log.add(id: "group:system", name: "cloudd", bytesIn: 10, bytesOut: 0, on: "2026-05-05")
        log.add(id: "group:system", name: "geod", bytesIn: 5, bytesOut: 1, on: "2026-05-05")
        log.add(id: "group:system", name: "cloudd", bytesIn: 1, bytesOut: 0, on: "2026-05-05")
        let e = log.days["2026-05-05"]!["group:system"]!
        XCTAssertEqual(e.name, "macOS Services")
        XCTAssertEqual(e.children, ["cloudd": 11, "geod": 6])
        XCTAssertEqual(e.topChildren(), "cloudd, geod")
        let old = #"{"days":{"2026-05-05":{"a":{"name":"A","bytesIn":3}}}}"#.data(using: .utf8)!
        XCTAssertEqual(try JSONDecoder().decode(UsageLog.self, from: old).days["2026-05-05"]!["a"]!.children, [:])
    }

    func testMigrationFoldsAndIsIdempotent() {
        var log = UsageLog()
        log.add(id: "a", name: "A", bytesIn: 1, bytesOut: 0, on: "2026-05-05")
        log.days["2026-05-05", default: [:]]["proc:cloudd"] = UsageEntry(name: "cloudd", bytesIn: 10, bytesOut: 2, active: 12)
        log.days["2026-05-05"]!["proc:curl"] = UsageEntry(name: "curl", bytesIn: 4)
        log.days["2026-05-05"]!["proc:mystery"] = UsageEntry(name: "mystery", bytesIn: 1)
        let pick: (String) -> ProcessGroup = { ["cloudd": .system, "curl": .cli][$0] ?? .other }
        XCTAssertTrue(log.migrateProcessEntries(group: pick))
        let d = log.days["2026-05-05"]!
        XCTAssertEqual(Set(d.keys), ["a", "group:system", "group:cli", "group:other"])
        XCTAssertEqual(d["group:system"]!.total, 12)
        XCTAssertEqual(d["group:system"]!.active, 12)
        XCTAssertEqual(d["group:system"]!.children, ["cloudd": 12])
        XCTAssertFalse(log.migrateProcessEntries(group: pick))
    }

    func testIndexLookupPrefixAndSources() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let bin = dir.appending(path: "bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: bin.appending(path: "averyverylongtoolname").path, contents: Data())
        let idx = ProcessGroup.BinaryIndex(dirs: [bin.path], deepDirs: [])
        XCTAssertEqual(ProcessGroup.lookup(name: "averyverylongtoolname", index: idx, isApple: { _ in false }), .cli)
        XCTAssertEqual(ProcessGroup.lookup(name: "averyverylongtoo", index: idx, isApple: { _ in false }), .cli)  // truncated by nettop
        XCTAssertEqual(ProcessGroup.lookup(name: "nope", index: idx, isApple: { _ in false }), .other)
        XCTAssertEqual(ProcessGroup.lookup(name: "com.apple.geod", index: idx), .system)
        let run = ProcessGroup.BinaryIndex(dirs: [], deepDirs: [], running: ["remotepairingd": "/usr/libexec/remotepairingd"])
        XCTAssertEqual(ProcessGroup.lookup(name: "remotepairingd", index: run, isApple: { _ in true }), .system)
        var log = UsageLog()
        log.days["2026-05-05"] = ["proc:x": UsageEntry(name: "x", bytesIn: 1)]
        XCTAssertEqual(log.legacyProcessNames(), ["x"])
    }

    func testBinaryIndexReadsLaunchdPlists() throws {
        let tmp = NSTemporaryDirectory() + "pg-\(UUID().uuidString)"
        let fm = FileManager.default
        try fm.createDirectory(atPath: tmp + "/ld", withIntermediateDirectories: true)
        try fm.createDirectory(atPath: tmp + "/deep/X.framework/Versions/A/XPCServices/Y.xpc/Contents/MacOS", withIntermediateDirectories: true)
        defer { try? fm.removeItem(atPath: tmp) }
        func write(_ name: String, _ d: [String: Any]) throws {
            try PropertyListSerialization.data(fromPropertyList: d, format: .xml, options: 0).write(to: URL(fileURLWithPath: tmp + "/ld/" + name))
        }
        try write("a.plist", ["Label": "com.apple.geod", "Program": "/usr/libexec/geod"])
        try write("b.plist", ["Label": "com.apple.storekitd", "ProgramArguments": ["/System/Library/PrivateFrameworks/StoreKit.framework/storekitd", "-x"]])
        try write("c.plist", ["Label": "relative", "ProgramArguments": ["nope"]])
        let exe = tmp + "/deep/X.framework/Versions/A/XPCServices/Y.xpc/Contents/MacOS/deepd"
        fm.createFile(atPath: exe, contents: Data("x".utf8), attributes: [.posixPermissions: 0o755])
        let index = ProcessGroup.BinaryIndex(dirs: [], deepDirs: [tmp + "/deep"], launchd: [tmp + "/ld"])
        XCTAssertEqual(index.path(for: "geod"), "/usr/libexec/geod")
        XCTAssertEqual(index.path(for: "com.apple.storekitd"), "/System/Library/PrivateFrameworks/StoreKit.framework/storekitd")
        XCTAssertEqual(index.path(for: "storekitd"), "/System/Library/PrivateFrameworks/StoreKit.framework/storekitd")
        XCTAssertNil(index.path(for: "nope"))
        XCTAssertEqual(index.path(for: "deepd"), exe)
        XCTAssertEqual(ProcessGroup.lookup(name: "geod", index: index, isApple: { _ in true }), .system)
    }

    func testRehomeOtherMovesSharesOnce() {
        var log = UsageLog()
        log.days["2026-05-05"] = ["group:other": UsageEntry(name: "Other", bytesIn: 80, bytesOut: 20, active: 50,
                                                           children: ["geod": 60, "mystery": 30, "curl": 10])]
        let pick: (String) -> ProcessGroup = { ["geod": .system, "curl": .cli][$0] ?? .other }
        XCTAssertTrue(ProcessGroup.rehomeOther(in: &log, group: pick))
        let d = log.days["2026-05-05"]!
        XCTAssertEqual(d["group:system"]?.bytesIn, 48)
        XCTAssertEqual(d["group:system"]?.bytesOut, 12)
        XCTAssertEqual(d["group:system"]?.active, 30)
        XCTAssertEqual(d["group:system"]?.children, ["geod": 60])
        XCTAssertEqual(d["group:cli"]?.bytesIn, 8)
        XCTAssertEqual(d["group:other"]?.children, ["mystery": 30])
        XCTAssertEqual(d["group:other"]?.bytesIn, 24)
        XCTAssertFalse(ProcessGroup.rehomeOther(in: &log, group: pick))
    }
}
