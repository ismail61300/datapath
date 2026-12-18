import XCTest
@testable import DataPath

final class ConnectionTests: XCTestCase {
    func testParsesIPv4AndQuic() {
        guard case .connection(let c)? = ConnectionParser.parse(line: "tcp4 172.20.10.2:61626<->17.57.146.55:5223,6074,14596,\r") else { return XCTFail() }
        XCTAssertEqual(c, ConnectionRow(proto: "tcp4", local: "172.20.10.2:61626", remoteIP: "17.57.146.55", remotePort: 5223, bytesIn: 6074, bytesOut: 14596))
        guard case .connection(let q)? = ConnectionParser.parse(line: "quic4 172.20.10.2:64490<->17.248.248.120:443,4252,5392,") else { return XCTFail() }
        XCTAssertEqual(q.proto, "quic4")
        XCTAssertEqual(q.remotePort, 443)
    }

    func testParsesIPv6PortAfterDot() {
        guard case .connection(let c)? = ConnectionParser.parse(line: "tcp6 2a02:1::5.52100<->2606:4700::6810:84e5.443,10,20,") else { return XCTFail() }
        XCTAssertEqual(c.remoteIP, "2606:4700::6810:84e5")
        XCTAssertEqual(c.remotePort, 443)
    }

    func testSkipsLocalWildcardAndLinkLocal() {
        for l in ["tcp4 127.0.0.1:8021<->*:*,,,", "tcp6 ::1.8021<->*.*,,,", "udp4 *:5353<->*:*,2208111,605007,",
                  "tcp4 192.168.1.5:1<->192.168.1.9:80,1,2,", "udp4 10.0.0.2:5353<->224.0.0.251:5353,1,2,",
                  "tcp6 fe80::dc51:f1d8:83e6:5b58%utun4.1024<->fe80::7c3c:4167:a85:4eee%utun4.1024,1045,1496,"] {
            XCTAssertNil(ConnectionParser.parse(line: l), l)
        }
    }

    func testProcessRowsWithDotsAndSpaces() {
        XCTAssertEqual(ConnectionParser.parse(line: "Spark Desktop H.1003,432108,159010,\r"),
                       .process(NettopSample(name: "Spark Desktop H", pid: 1003, bytesIn: 432108, bytesOut: 159010)))
        XCTAssertEqual(ConnectionParser.parse(line: "com.foo.bar.77,1,2,"),
                       .process(NettopSample(name: "com.foo.bar", pid: 77, bytesIn: 1, bytesOut: 2)))
        XCTAssertEqual(ConnectionParser.parse(line: ",bytes_in,bytes_out,\r"), .header)
    }

    func testTrackerBaselineThenDelta() {
        var t = ConnectionTracker()
        t.beginBatch()
        XCTAssertTrue(t.delta(key: "a", inn: 100, out: 50) == (0, 0))   // baseline
        t.beginBatch()
        XCTAssertTrue(t.delta(key: "a", inn: 130, out: 50) == (30, 0))
        XCTAssertTrue(t.delta(key: "b", inn: 7, out: 9) == (7, 9))      // new connection counts in full
        t.beginBatch()
        XCTAssertTrue(t.delta(key: "a", inn: 10, out: 5) == (10, 5))    // counter dropped: new base
        t.beginBatch()                                                  // b missing from last batch: forgotten
        XCTAssertTrue(t.delta(key: "b", inn: 3, out: 3) == (3, 3))
    }

    @MainActor func testMonitorGroupsLinesIntoUpdates() {
        let m = ConnectionMonitor()
        let sample = { (n: Int) in [",bytes_in,bytes_out,\r", "foo.1,0,0,\r",
            "tcp4 10.0.0.2:5000<->93.184.216.34:443,\(n),\(n * 2),\r", "udp4 *:5353<->*:*,1,1,\r"] }
        XCTAssertTrue(m.handle(lines: sample(100)).isEmpty)
        let u = m.handle(lines: sample(150))
        XCTAssertEqual(u.count, 1)
        XCTAssertEqual(u[0].ip, "93.184.216.34")
        XCTAssertEqual(u[0].bytesIn, 50)
        XCTAssertEqual(u[0].bytesOut, 100)
        m.apply(u)
        XCTAssertEqual(m.apps.first?.hosts.first?.bytesIn, 50)
    }
}
