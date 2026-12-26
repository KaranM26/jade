import Foundation

// Typed wrappers over `CloudClient.invoke("bank", …)`, decoding exactly what
// `supabase/functions/bank/index.ts` returns for each op.

public struct BankListing: Codable, Sendable, Equatable {
    public let name: String
    public let country: String
    public let logo: String?
}

/// One row of `fetch_tx`'s response. `mcc` sometimes arrives as a JSON number
/// rather than a string, depending on the bank — decoded leniently either way.
public struct FetchedTransaction: Codable, Sendable, Equatable {
    public let externalID: String?
    public let date: String
    public let merchant: String
    public let amount: Double
    public let currency: String?
    public let side: String
    public let mcc: String?
    /// Flow 12: when the shop happened (`tx_date`, when the bank gives it) vs when it booked. Optional, lenient:
    /// an older function build or a bank that omits them leaves nil.
    public let txDate: String?
    public let bookingDate: String?
    public let valueDate: String?

    enum CodingKeys: String, CodingKey {
        case externalID = "external_id", txDate = "tx_date", bookingDate = "booking_date", valueDate = "value_date"
        case date, merchant, amount, currency, side, mcc
    }

    public init(externalID: String?, date: String, merchant: String, amount: Double,
                currency: String?, side: String, mcc: String?,
                txDate: String? = nil, bookingDate: String? = nil, valueDate: String? = nil) {
        self.externalID = externalID; self.date = date; self.merchant = merchant
        self.amount = amount; self.currency = currency; self.side = side; self.mcc = mcc
        self.txDate = txDate; self.bookingDate = bookingDate; self.valueDate = valueDate
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        externalID = try c.decodeIfPresent(String.self, forKey: .externalID)
        date = try c.decode(String.self, forKey: .date)
        merchant = try c.decode(String.self, forKey: .merchant)
        amount = try c.decode(Double.self, forKey: .amount)
        currency = try c.decodeIfPresent(String.self, forKey: .currency)
        side = try c.decode(String.self, forKey: .side)
        if let s = try? c.decode(String.self, forKey: .mcc) { mcc = s }
        else if let i = try? c.decode(Int.self, forKey: .mcc) { mcc = String(i) }
        else { mcc = nil }
        txDate = try? c.decodeIfPresent(String.self, forKey: .txDate)
        bookingDate = try? c.decodeIfPresent(String.self, forKey: .bookingDate)
        valueDate = try? c.decodeIfPresent(String.self, forKey: .valueDate)
    }
}

public struct BankAPI: Sendable {
    private let client: CloudClient
    public init(client: CloudClient) { self.client = client }

    public func listBanks(country: String) async throws -> [BankListing] {
        struct Resp: Decodable { let banks: [BankListing] }
        let data = try await client.invoke("bank", body: ["op": "list_banks", "country": country])
        return try Self.decode(Resp.self, from: data).banks
    }

    public func connect(bankName: String, country: String, redirectURL: URL) async throws -> URL {
        struct Resp: Decodable { let url: String }
        let data = try await client.invoke("bank", body: [
            "op": "connect", "bank_name": bankName, "country": country, "redirect_url": redirectURL.absoluteString,
        ])
        let resp = try Self.decode(Resp.self, from: data)
        guard let url = URL(string: resp.url) else { throw CloudError.decoding(String(localized: "connect: not a URL: \(resp.url)")) }
        return url
    }

    public func finalize(code: String) async throws -> [BankConnection] {
        struct Resp: Decodable { let accounts: [BankConnection] }
        let data = try await client.invoke("bank", body: ["op": "finalize", "code": code])
        return try Self.decode(Resp.self, from: data).accounts
    }

    public func fetchTransactions(accountUID: String, dateFrom: String) async throws -> (rows: [FetchedTransaction], from: String) {
        struct Resp: Decodable { let transactions: [FetchedTransaction]; let from: String }
        let data = try await client.invoke("bank", body: ["op": "fetch_tx", "account_uid": accountUID, "date_from": dateFrom])
        let resp = try Self.decode(Resp.self, from: data)
        return (resp.transactions, resp.from)
    }

    /// G10: the latest balance per account (the edge function picks the booked one). Only the
    /// account ids go out, as for a sync.
    public func balances(accountUIDs: [String]) async throws -> [FetchedBalance] {
        struct Resp: Decodable { let balances: [FetchedBalance] }
        let data = try await client.invoke("bank", body: ["op": "balances", "account_uids": Array(accountUIDs.prefix(20))])
        return try Self.decode(Resp.self, from: data).balances
    }

    /// Ends the consent at the bank. `releaseOnly`: only free the cap slot, keeping the consent
    /// (a renewal that hit the cap, before the new consent exists).
    public func forgetSession(_ sessionID: String, releaseOnly: Bool = false) async throws {
        struct Resp: Decodable { let ok: Bool? }
        let data = try await client.invoke("bank", body: ["op": "forget_session", "session_id": sessionID, "release_only": releaseOnly])
        _ = try Self.decode(Resp.self, from: data)
    }

    // MARK: - The error envelope every op shares

    private struct GateEnvelope: Decodable { let error: String; let gate: GateDenial }
    private struct ErrorEnvelope: Decodable { let error: String? }

    private static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        if let g = try? JSONDecoder().decode(GateEnvelope.self, from: data), g.error == "gate" {
            throw CloudError.gate(g.gate)
        }
        if let e = try? JSONDecoder().decode(ErrorEnvelope.self, from: data), let message = e.error {
            throw CloudError.server(message)
        }
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch { throw CloudError.decoding("\(T.self): \(error)") }
    }
}
