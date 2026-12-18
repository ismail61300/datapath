import XCTest
@testable import DataPath

@MainActor
final class ScriptingTests: XCTestCase {
    func testKeys() {
        let saved = UserDefaults.standard.object(forKey: ActivationMode.defaultsKey)
        defer { UserDefaults.standard.set(saved, forKey: ActivationMode.defaultsKey) }
        NSApp.setValue("always", forKey: "scriptMode")
        XCTAssertEqual(NSApp.value(forKey: "scriptMode") as? String, "always")
        XCTAssertNotNil(NSApp.value(forKey: "scriptActive") as? Bool)
        XCTAssertFalse((NSApp.value(forKey: "scriptProfileNames") as? [String] ?? []).isEmpty)
        for k in ["scriptTodayDownload", "scriptTodayUpload", "scriptDownloadSpeed", "scriptUploadSpeed"] {
            XCTAssertNotNil(NSApp.value(forKey: k) as? Double, k)
        }
        XCTAssertNotNil(NSApp.value(forKey: "scriptBlockingAll") as? Bool)
        XCTAssertNotNil(NSApp.value(forKey: "scriptCurrentProfile") as? String)
    }
}

/// Real Apple Event path (sdef -> KVC), sent from inside the app so no Automation (TCC) prompt is involved.
@MainActor
final class ScriptingAppleEventTests: XCTestCase {
    private func run(_ src: String) -> NSAppleEventDescriptor? {
        var err: NSDictionary?
        let r = NSAppleScript(source: "tell application id \"com.datapath.DataPath\" to " + src)?.executeAndReturnError(&err)
        XCTAssertNil(err, "\(src): \(String(describing: err))")
        return r
    }

    func testGetAndSetThroughAppleEvents() {
        let saved = UserDefaults.standard.object(forKey: ActivationMode.defaultsKey)
        defer { UserDefaults.standard.set(saved, forKey: ActivationMode.defaultsKey) }
        _ = run("set mode to \"always\"")
        XCTAssertEqual(run("get mode")?.stringValue, "always")
        XCTAssertNotNil(run("get active"))
        XCTAssertGreaterThan(run("get profile names")?.numberOfItems ?? 0, 0)
        XCTAssertNotNil(run("get current profile")?.stringValue)
        for p in ["today download", "today upload", "download speed", "upload speed"] { XCTAssertNotNil(run("get " + p)?.doubleValue, p) }
        XCTAssertNotNil(run("get blocking all"))
    }
}
