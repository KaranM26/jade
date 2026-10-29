import Foundation

/// One row of the `watchlist` table: a symbol to read up on, with an optional note. No prices
/// are stored — live ones are fetched (Max) and held for the session only.
public struct WatchItem: Sendable, Equatable, Identifiable {
    public let id: String
    public let symbol: String
    public let name: String
    public let note: String
    public let createdAt: String
    public var key: String { symbol.uppercased() }
}

/// G7 — the Watchlist module. Ported from `renderWatchlist`, `secChip`, `watchSectorStrip`,
/// `saveWatch` and `removeWatch` in web/app.html; checked against watch_vectors.json
/// (`scratchpad/gen_watch_vectors.mjs`). The sector maths is `Portfolio.sectorSplit` by count.
public enum Watchlist {
    /// `secChip(sym)`: the sector a row is labelled with — "ETFs" for a fund, the sector for a
    /// stock that has one, nothing otherwise (never a wrong label).
    public static func chip(_ symbol: String, fund: [String: Portfolio.Fundamentals]) -> String? {
        guard let f = fund[symbol.uppercased()] else { return nil }
        if f.isFundLike { return "ETFs" }
        guard f.hasStats, let s = f.sector, !s.isEmpty else { return nil }
        let l = Portfolio.secLabel(s)
        return l.isEmpty ? nil : l
    }

    /// `watchSectorStrip()`: "2 Technology · 1 ETFs" — counts, never amounts; two items at least,
    /// and the unclassified bucket left out.
    public static func strip(_ items: [WatchItem], fund: [String: Portfolio.Fundamentals]) -> [(n: Int, label: String)] {
        guard items.count >= 2 else { return [] }
        return Portfolio.sectorSplit(items.map(\.symbol), fund: fund).buckets
            .filter { $0.slot != .unclassified }
            .map { (Int(($0.value + 0.5).rounded(.down)), $0.label) }
    }
}

extension JadeDB {
    /// The `watchlist` table, in stored order.
    public var watchlist: [WatchItem] {
        Self.table(rawObject, "watchlist").compactMap { r -> WatchItem? in
            guard let id = r["id"] as? String else { return nil }
            return WatchItem(id: id, symbol: r["symbol"] as? String ?? "", name: r["name"] as? String ?? "",
                             note: r["note"] as? String ?? "", createdAt: r["created_at"] as? String ?? "")
        }
    }

    /// `saveWatch` (and Ask's `add_watchlist`): an upsert by symbol. A symbol already on the list
    /// takes the new name and note but keeps its id and the day it was added (what a server upsert
    /// does; the web's local shim also swaps in a new id and date). nil for an empty symbol.
    public func savingWatch(symbol: String, name: String, note: String, now: Date = Date()) throws -> (db: JadeDB, id: String)? {
        func cut(_ s: String, _ n: Int) -> String { String(decoding: Array(s.utf16.prefix(n)), as: UTF16.self) }
        // 12, as the market search returns them ("NOVO-B.CO", "VWCE.DE"); the web's 8 cut longer listings in half
        let sym = cut(symbol.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(), 12)
        guard !sym.isEmpty else { return nil }
        var id = UUID().uuidString.lowercased()
        let next = try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            var t = Self.table(o, "watchlist")
            let fields: [String: Any] = ["symbol": sym, "name": cut(name.trimmingCharacters(in: .whitespacesAndNewlines), 80),
                                         "note": cut(note.trimmingCharacters(in: .whitespacesAndNewlines), 300)]
            if let i = t.firstIndex(where: { ($0["symbol"] as? String)?.uppercased() == sym }) {
                for (k, v) in fields { t[i][k] = v }
                id = t[i]["id"] as? String ?? id
            } else {
                var row = fields
                row["id"] = id; row["created_at"] = Self.isoNow(now)
                // the web's upsert matches on user_id + symbol: carry the store's owner so it still does
                if let uid = Self.table(o, "profiles").first?["user_id"] { row["user_id"] = uid }
                t.append(row)
            }
            o["watchlist"] = t
        })
        return (next, id)
    }

    /// `removeWatch` + `ptCleanupOrphans` in one write. Returns how many price targets went.
    public func removingWatch(ids: [String]) throws -> (db: JadeDB, targetsRemoved: Int) {
        var removed = 0
        let next = try JadeDB(plaintext: StoreWrite.apply(to: plaintext) { o in
            o["watchlist"] = Self.table(o, "watchlist").filter { !ids.contains($0["id"] as? String ?? "") }
            removed = Self.droppingOrphanTargets(&o)
        })
        return (next, removed)
    }

    /// `ptCleanupOrphans`: an unfired price target on a symbol neither held nor watched goes.
    static func droppingOrphanTargets(_ o: inout [String: Any]) -> Int {
        let own = Set((table(o, "holdings") + table(o, "watchlist")).map { String(describing: $0["symbol"] ?? "").uppercased() })
        let targets = table(o, "price_targets")
        let left = targets.filter { x in
            let fired = x["fired_at"].map { !($0 is NSNull) && !(($0 as? String)?.isEmpty ?? false) } ?? false
            return fired || own.contains(String(describing: x["symbol"] ?? "").uppercased())
        }
        if left.count != targets.count { o["price_targets"] = left }
        return targets.count - left.count
    }
}
