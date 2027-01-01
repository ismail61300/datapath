import Foundation

/// Bundle ID match: exact, or a helper process (`id + "."` prefix).
func isBlocked(identifier: String, blocked: Set<String>) -> Bool {
    guard !identifier.isEmpty else { return false }
    return blocked.contains { identifier == $0 || identifier.hasPrefix($0 + ".") }
}

/// Only literal addresses (strict `inet_pton`) can be local; any other hostname is not, except exactly `localhost`
/// (a name like `10.0.0.1.evil.com` must never bypass the filter). A zone suffix (`fe80::1%en0`) is ignored.
/// Local = unspecified, loopback, link-local, RFC1918/ULA, multicast, broadcast; IPv4-mapped IPv6 is judged as its IPv4.
func isLocalHost(_ host: String) -> Bool {
    var h = host.lowercased()
    if h == "localhost" { return true }
    if let i = h.firstIndex(of: "%") { h = String(h[..<i]) }
    var b = [UInt8](repeating: 0, count: 16)
    if inet_pton(AF_INET6, h, &b) == 1 {
        if b[0..<10].allSatisfy({ $0 == 0 }) && b[10] == 0xff && b[11] == 0xff { return isLocalV4(Array(b[12..<16])) }
        if b[0..<15].allSatisfy({ $0 == 0 }) && b[15] <= 1 { return true }   // :: and ::1
        return (b[0] == 0xfe && b[1] & 0xc0 == 0x80) || b[0] & 0xfe == 0xfc || b[0] == 0xff
    }
    // Darwin's inet_pton accepts leading zeros ("010.1.1.1", octal to some resolvers): reject them.
    if inet_pton(AF_INET, h, &b) == 1, h.split(separator: ".").allSatisfy({ $0 == "0" || !$0.hasPrefix("0") }) { return isLocalV4(Array(b[0..<4])) }
    return false
}

private func isLocalV4(_ p: [UInt8]) -> Bool {
    p[0] == 127 || p == [0, 0, 0, 0] || p[0] == 10 || (p[0] == 192 && p[1] == 168)
        || (p[0] == 172 && (16...31).contains(p[1])) || (p[0] == 169 && p[1] == 254)
        || (224...239).contains(p[0]) || p == [255, 255, 255, 255]
}

/// Flow table full: the oldest flows (up to `count`) of the app that holds the most, so one app cannot get
/// another app's connections closed. `order` is oldest first and may hold finished ids (no owner).
func flowsToEvict(order: [UUID], owners: [UUID: String], count: Int) -> [UUID] {
    let sizes = Dictionary(grouping: owners.values) { $0 }.mapValues(\.count)
    guard let top = sizes.max(by: { ($0.value, $0.key) < ($1.value, $1.key) })?.key else { return [] }
    return Array(order.lazy.filter { owners[$0] == top }.prefix(count))
}
