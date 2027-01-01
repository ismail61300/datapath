import XCTest
@testable import DataPath

final class FilterMatchTests: XCTestCase {
    func testFlowTableQuotaOnlyCostsTheOwnerPastIt() {
        var t = FlowTable<Int>(limit: 100, quota: 8)
        let quiet = UUID()
        XCTAssertEqual(t.insert(-1, id: quiet, owner: "quiet"), [])   // oldest of all, must survive
        var out: [Int] = []
        for i in 0..<9 { out += t.insert(i, id: UUID(), owner: "busy") }
        XCTAssertEqual(out, [0, 1])
        XCTAssertEqual(t[quiet], -1)
        XCTAssertEqual(t.count, 8)
    }

    func testFlowTableLimitTakesFromTheLargestOwner() {
        var t = FlowTable<String>(limit: 10, quota: 8)
        var out: [String] = []
        for i in 0..<3 { out += t.insert("small\(i)", id: UUID(), owner: "small") }
        for i in 0..<8 { out += t.insert("big\(i)", id: UUID(), owner: "big") }
        XCTAssertEqual(out, ["big0", "big1"])
    }

    func testFlowTableForgetsClosedFlows() {
        var t = FlowTable<Int>(limit: 100, quota: 8)
        for i in 0..<5000 {   // open and close: never reaches the quota
            let id = UUID()
            XCTAssertEqual(t.insert(i, id: id, owner: "a"), [])
            t.remove(id)
            t.remove(id)   // a second report is harmless
        }
        XCTAssertEqual(t.count, 0)
        let id = UUID()
        _ = t.insert(1, id: id, owner: "a")
        XCTAssertEqual(t.insert(2, id: id, owner: "a"), [])   // same flow again replaces
        t.update(id) { $0 += 1 }
        XCTAssertEqual(t[id], 3)
        XCTAssertEqual(t.count, 1)
    }

    func testExactAndHelper() {
        let b: Set<String> = ["com.google.Chrome"]
        XCTAssertTrue(isBlocked(identifier: "com.google.Chrome", blocked: b))
        XCTAssertTrue(isBlocked(identifier: "com.google.Chrome.helper", blocked: b))
        XCTAssertFalse(isBlocked(identifier: "com.google.ChromeX", blocked: b))
        XCTAssertFalse(isBlocked(identifier: "com.apple.Safari", blocked: b))
        XCTAssertFalse(isBlocked(identifier: "", blocked: b))
        XCTAssertFalse(isBlocked(identifier: "com.google.Chrome", blocked: []))
    }

    func testLocalHosts() {
        for h in ["127.0.0.1", "::1", "10.1.2.3", "192.168.1.5", "172.16.0.1", "172.31.9.9", "169.254.1.1", "fe80::1",
                  "224.0.0.251", "239.255.255.250", "ff02::fb", "255.255.255.255", "192.168.1.5%en0", "fe80::1%en0",
                  "0.0.0.0", "::", "::ffff:10.0.0.1", "::ffff:127.0.0.1", "::ffff:a00:1", "::FFFF:192.168.1.5", "localhost", "fd00::1", "fc00::1", "febf::1"] {
            XCTAssertTrue(isLocalHost(h), h)
        }
        for h in ["8.8.8.8", "172.32.0.1", "1.1.1.1", "2001:db8::1", "223.1.1.1", "255.255.255.254", "2001:db8::1%en0",
                  "::ffff:8.8.8.8", "::ffff:808:808",
                  "10.0.0.1.evil.com", "10.x.1.2.3", "127.0.0.1.nip.io", "192.168.1.1a", "fc.example.com", "010.1.1.1", "10.1", "127.1", "0x7f.0.0.1", "fe80.example.com", "localhost.evil.com", ""] {
            XCTAssertFalse(isLocalHost(h), h)
        }
    }
}
