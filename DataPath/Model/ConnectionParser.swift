import Foundation

/// One connection row of `nettop -x -n -J bytes_in,bytes_out` (no `-P`): `tcp4 local:port<->remote:port,in,out,`.
/// IPv6 rows write the port after a dot: `tcp6 fe80::1%utun4.1024<->2606:4700::1.443,in,out,`.
struct ConnectionRow: Equatable {
    var proto: String      // tcp4, tcp6, udp4, udp6, quic4 ...
    var local: String
    var remoteIP: String
    var remotePort: Int
    var bytesIn: UInt64
    var bytesOut: UInt64
    /// Identity of the socket inside one process.
    var key: String { "\(proto) \(local)<->\(remoteIP):\(remotePort)" }
}

enum ConnectionLine: Equatable {
    case header
    case process(NettopSample)           // `name.pid,in,out,`
    case connection(ConnectionRow)       // only rows with a real, non-local remote
}

enum ConnectionParser {
    /// nil for blank/garbage and for connection rows to skip: unconnected sockets (`*:*`), local, loopback,
    /// multicast, link-local remotes. A skipped row must not be mistaken for a process row, hence the nil.
    static func parse(line raw: String) -> ConnectionLine? {
        let line = raw.hasSuffix("\r") ? String(raw.dropLast()) : raw
        if NettopParser.isHeader(line) { return .header }
        guard line.contains("<->") else { return NettopParser.parse(line: line).map(ConnectionLine.process) }
        let fields = line.split(separator: ",", omittingEmptySubsequences: false)
        guard fields.count >= 3, let inn = UInt64(fields[1]), let out = UInt64(fields[2]),
              let space = fields[0].firstIndex(of: " ") else { return nil }
        let proto = String(fields[0][..<space])
        let pair = fields[0][fields[0].index(after: space)...].components(separatedBy: "<->")
        guard pair.count == 2, let (ip, port) = splitAddress(pair[1], v6: proto.hasSuffix("6")),
              !isLocalHost(ip) else { return nil }
        return .connection(ConnectionRow(proto: proto, local: pair[0], remoteIP: ip, remotePort: port,
                                         bytesIn: inn, bytesOut: out))
    }

    /// `1.2.3.4:443` (v4) or `2606:4700::1.443` (v6). nil for wildcards (`*:*`, `*.*`).
    static func splitAddress(_ s: String, v6: Bool) -> (String, Int)? {
        guard let sep = s.lastIndex(of: v6 ? "." : ":"), let port = Int(s[s.index(after: sep)...]),
              s[..<sep] != "*" else { return nil }
        return (String(s[..<sep]), port)
    }
}
