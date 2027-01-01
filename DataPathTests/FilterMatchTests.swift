import XCTest
@testable import DataPath

final class FilterMatchTests: XCTestCase {
    func testEvictionOnlyHitsTheAppWithMostFlows() {
        let quiet = UUID(), finished = UUID(), busy = (0..<5).map { _ in UUID() }
        var owners = Dictionary(uniqueKeysWithValues: busy.map { ($0, "busy") })
        owners[quiet] = "quiet"   // oldest of all, must survive
        XCTAssertEqual(flowsToEvict(order: [quiet, finished] + busy, owners: owners, count: 2), Array(busy.prefix(2)))
        XCTAssertEqual(flowsToEvict(order: [], owners: [:], count: 2), [])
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
