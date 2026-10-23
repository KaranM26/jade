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

    private func call(_ fn: String, _ body: sending [String: Any]) async throws -> [String: Any] {
        let data = try await client.invoke(fn, body: body)
        struct Gate: Decodable { let error: String; let gate: GateDenial }
        if let g = try? JSONDecoder().decode(Gate.self, from: data), g.error == "gate" { throw CloudError.gate(g.gate) }
        guard let o = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw CloudError.decoding(fn) }
        if let e = o["error"] as? String { throw CloudError.server(e) }
        return o
    }
}
