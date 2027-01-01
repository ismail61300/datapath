import Foundation

/// Open flows by id, counted per owner. An owner past `quota` loses its own oldest entries; past `limit` the
/// largest owner does, so no owner can push out a smaller one's.
struct FlowTable<Value> {
    private struct Entry { var value: Value; let owner: String }
    private struct Owned { var order: [UUID] = []; var count = 0 }   // oldest first; may hold removed ids
    private var entries: [UUID: Entry] = [:]
    private var owners: [String: Owned] = [:]
    private let limit: Int, quota: Int

    init(limit: Int, quota: Int) { self.limit = limit; self.quota = quota }

    var count: Int { entries.count }
    subscript(id: UUID) -> Value? { entries[id]?.value }
    func filter(_ match: (Value) -> Bool) -> [(key: UUID, value: Value)] {
        entries.compactMap { match($0.value.value) ? ($0.key, $0.value.value) : nil }
    }
    mutating func update(_ id: UUID, _ change: (inout Value) -> Void) {
        if var e = entries[id] { change(&e.value); entries[id] = e }
    }

    /// Returns the values that had to go to make room.
    mutating func insert(_ value: Value, id: UUID, owner: String) -> [Value] {
        remove(id)
        entries[id] = Entry(value: value, owner: owner)
        var o = owners.removeValue(forKey: owner) ?? Owned()
        o.order.append(id)
        o.count += 1
        if o.order.count > o.count * 2 + 64 { o.order.removeAll { entries[$0] == nil } }
        owners[owner] = o
        // A quarter at a time, so a full table does not evict on every insert.
        var out = o.count > quota ? evict(owner, max(1, quota / 4)) : []
        while entries.count > limit, let top = owners.max(by: { ($0.value.count, $0.key) < ($1.value.count, $1.key) }) {
            out += evict(top.key, max(1, top.value.count / 4))
        }
        return out
    }

    mutating func remove(_ id: UUID) {
        guard let e = entries.removeValue(forKey: id) else { return }
        owners[e.owner]?.count -= 1
        if owners[e.owner]?.count == 0 { owners[e.owner] = nil }
    }

    private mutating func evict(_ owner: String, _ n: Int) -> [Value] {
        var out: [Value] = []
        for id in owners[owner]?.order ?? [] where out.count < n {
            guard let e = entries[id] else { continue }
            out.append(e.value)
            remove(id)
        }
        return out
    }
}
