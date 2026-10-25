import Foundation

// Typed wrappers over `CloudClient.invoke` for the `quotes` and `market` functions
// (`fetchQuotes` and `loadMarketData` in web/app.html). Only public ticker symbols are
// sent — never a quantity, a price paid or a value. Both are Max-only on the server: a
// denial arrives as HTTP 200 with `{error:"gate", gate}` and is thrown as `CloudError.gate`.

public struct Quote: Codable, Sendable, Equatable {
    public let price: Double
    public let change: Double?
    public let changePct: Double?
    public let currency: String?
    public let asOf: String?
    public init(price: Double, change: Double? = nil, changePct: Double? = nil, currency: String? = nil, asOf: String? = nil) {
        self.price = price; self.change = change; self.changePct = changePct; self.currency = currency; self.asOf = asOf
    }
}

public struct MarketAPI: Sendable {
    private let client: CloudClient
    public init(client: CloudClient) { self.client = client }

    /// Upper-cased, trimmed, de-duplicated, first 25 — the server's own cap.
    public static func symbols(_ raw: [String]) -> [String] {
        var seen = Set<String>()
        return raw.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() }
            .filter { !$0.isEmpty && seen.insert($0).inserted }.prefix(25).map { $0 }
    }

    public func quotes(_ symbols: [String]) async throws -> [String: Quote] {
        let syms = Self.symbols(symbols)
        guard !syms.isEmpty else { return [:] }
        let o = try await call("quotes", ["symbols": syms])
        let q = o["quotes"] as? [String: Any] ?? [:]
        return q.compactMapValues { v in
            guard let d = try? JSONSerialization.data(withJSONObject: v) else { return nil }
            return try? JSONDecoder().decode(Quote.self, from: d)
        }
    }

    /// `history`: ~90 daily closes per symbol. A symbol the server has no data for maps to an
    /// empty series, so it is not asked for again this session.
    public func history(_ symbols: [String]) async throws -> [String: [Portfolio.Close]] {
        let syms = Self.symbols(symbols)
        guard !syms.isEmpty else { return [:] }
        let s = try await call("market", ["op": "history", "symbols": syms])["series"] as? [String: Any] ?? [:]
        var out: [String: [Portfolio.Close]] = [:]
        for k in syms {
            out[k] = (s[k] as? [[String: Any]] ?? []).compactMap { p in
                guard let d = p["d"] as? String, let c = (p["c"] as? NSNumber)?.doubleValue else { return nil }
                return Portfolio.Close(d: d, c: c)
            }
        }
        return out
    }

    /// `fundamentals`: a tagged record per symbol it could resolve. An absent symbol means "ask
    /// again later" and is left out of the result.
    public func fundamentals(_ symbols: [String]) async throws -> [String: Portfolio.Fundamentals] {
        let syms = Self.symbols(symbols)
        guard !syms.isEmpty else { return [:] }
        let f = try await call("market", ["op": "fundamentals", "symbols": syms])["fundamentals"] as? [String: Any] ?? [:]
        var out: [String: Portfolio.Fundamentals] = [:]
        for k in syms where f.keys.contains(k) { out[k] = Portfolio.Fundamentals(json: f[k]) }
        return out
    }

    /// `news`: dated public headlines, most recent first — fetched only when a read is asked for.
    public func news(_ symbol: String) async throws -> [StockDetail.Headline]? {
        let syms = Self.symbols([symbol])
        guard let k = syms.first else { return nil }
        let n = try await call("market", ["op": "news", "symbols": syms])["news"] as? [String: Any] ?? [:]
        guard n.keys.contains(k) else { return nil }   // absent = unresolved, ask again next time
        return (n[k] as? [[String: Any]] ?? []).compactMap { h in
            guard let t = h["title"] as? String, let d = h["date"] as? String else { return nil }
            return StockDetail.Headline(title: t, date: d, source: h["source"] as? String ?? "")
        }
    }

    /// A name or ticker the user is typing → listings the app can price, best first. The query
    /// is forwarded to the data provider and never stored (see supabase/functions/market/search.ts).
    public struct SearchHit: Sendable, Equatable, Identifiable {
        public let symbol, name, exchange, type, currency: String
        public var id: String { symbol }
        public init(symbol: String, name: String, exchange: String, type: String, currency: String) {
            self.symbol = symbol; self.name = name; self.exchange = exchange; self.type = type; self.currency = currency
        }
    }
    public func search(_ query: String) async throws -> [SearchHit] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let r = try await call("market", ["op": "search", "q": String(q.prefix(40))])["results"] as? [[String: Any]] ?? []
        return r.compactMap { h in
            guard let s = h["symbol"] as? String, !s.isEmpty else { return nil }
            return SearchHit(symbol: s, name: h["name"] as? String ?? "", exchange: h["exchange"] as? String ?? "",
                             type: h["type"] as? String ?? "", currency: h["currency"] as? String ?? "")
        }
    }

    /// `stock-read`: the two-part read. The body comes from `StockDetail.readPayload`.
    public func stockRead(_ payload: sending [String: Any]) async throws -> StockDetail.Read {
        let o = try await call("stock-read", payload)
        let r = StockDetail.Read(moved: StockDetail.deDash(o["moved"] as? String ?? ""), read: StockDetail.deDash(o["read"] as? String ?? ""))
        guard !r.moved.isEmpty || !r.read.isEmpty else { throw CloudError.decoding("stock-read") }
        return r
    }

    /// `discover`: only the watchlist's symbols and names leave the phone — never a note.
    public func discover(_ watch: [WatchItem]) async throws -> [DiscoverItem] {
        let wl: [[String: String]] = watch.map { ["symbol": $0.symbol.uppercased(), "name": $0.name] }
        guard !wl.isEmpty else { return [] }
        let items = (try await call("discover", ["watchlist": wl, "lang": L10n.language])["discover"] as? [Any] ?? []).compactMap(DiscoverItem.init(json:))
        guard !items.isEmpty else { throw CloudError.decoding("discover") }
        return items
    }

    private func call(_ fn: String, _ body: sending [String: Any]) async throws -> [String: Any] {
        let data = try await client.invoke(fn, body: body)
        struct Gate: Decodable { let error: String; let gate: GateDenial }
        if let g = try? JSONDecoder().decode(Gate.self, from: data), g.error == "gate" { throw CloudError.gate(g.gate) }
        guard let o = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw CloudError.decoding(fn) }
        if let e = o["error"] as? String { throw CloudError.server(e) }
        return o
    }
}
