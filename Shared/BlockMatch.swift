import Foundation

/// Bundle ID match: exact, or a helper process (`id + "."` prefix).
func isBlocked(identifier: String, blocked: Set<String>) -> Bool {
    guard !identifier.isEmpty else { return false }
    return blocked.contains { identifier == $0 || identifier.hasPrefix($0 + ".") }
}

/// Unspecified (0.0.0.0, ::), IPv4-mapped IPv6 (judged as its IPv4), loopback, link-local, RFC1918/ULA, multicast and broadcast addresses are never blocked.
/// A zone suffix (`fe80::1%en0`) is ignored.
func isLocalHost(_ host: String) -> Bool {
    var h = host.lowercased()
    if let i = h.firstIndex(of: "%") { h = String(h[..<i]) }
    if h == "::1" || h == "::" || h == "localhost" { return true }
    if h.hasPrefix("::ffff:") {   // IPv4-mapped: judge the embedded IPv4 (dotted or hex form)
        let rest = String(h.dropFirst(7))
        let hex = rest.split(separator: ":").compactMap { UInt32($0, radix: 16) }
        if rest.contains(".") { h = rest }
        else if hex.count == 2, hex.allSatisfy({ $0 <= 0xffff }) { h = "\(hex[0] >> 8).\(hex[0] & 255).\(hex[1] >> 8).\(hex[1] & 255)" }
    }
    if h.contains(":") { return h.hasPrefix("fe80:") || h.hasPrefix("fc") || h.hasPrefix("fd") || h.hasPrefix("ff") }
    let p = h.split(separator: ".").compactMap { Int($0) }
    guard p.count == 4 else { return false }
    return p[0] == 127 || p == [0, 0, 0, 0] || p[0] == 10 || (p[0] == 192 && p[1] == 168)
        || (p[0] == 172 && (16...31).contains(p[1])) || (p[0] == 169 && p[1] == 254)
        || (224...239).contains(p[0]) || p == [255, 255, 255, 255]
}
