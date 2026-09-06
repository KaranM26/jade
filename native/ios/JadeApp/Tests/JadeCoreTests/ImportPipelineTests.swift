import Testing
import Foundation
@testable import JadeCore
import JadeStore

// The whole path from a file the WEB BUILD sealed to the model the screen draws:
//
//   .finlybackup (v2, JS-sealed) → JadeStore.open → JadeDB → OverviewModel
//
// The bytes are not constructed here. They come from migration_vectors.json,
// which `scratchpad/gen_migration_vectors.mjs` produces by running the real
// `sealPortable()` out of web/app.html. If the two ever disagree about the
// envelope, this file is where it shows.

struct ImportPipelineTests {

    struct Fixture: Decodable {
        let secret: String
        let store: JadeStore.Envelope
        let portable: Portable
        struct Portable: Decodable { let passphrase: String; let store: JadeStore.Envelope }
    }

    static let fixture: Fixture = {
        guard let url = Bundle.module.url(forResource: "migration_vectors", withExtension: "json"),
              let data = try? Data(contentsOf: url) else {
            fatalError("migration_vectors.json missing — run scratchpad/gen_migration_vectors.mjs")
        }
        return try! JSONDecoder().decode(Fixture.self, from: data)
    }()

    static func portableFileBytes() throws -> Data {
        try JSONEncoder().encode(fixture.portable.store)
    }

    // ── the pipeline ──────────────────────────────────────────────────────
    @Test("a portable backup sealed by the web build decodes into a JadeDB")
    func opensAndDecodes() throws {
        let f = Self.fixture
        let opened = try DeviceStore.decode(portableFile: try Self.portableFileBytes(),
                                            passphrase: f.portable.passphrase)
        #expect(opened.db.profiles.count == 1)
        #expect(opened.db.transactions.count == 5)
        #expect(opened.db.customCategories.count == 2)
        #expect(opened.db.skipped.isEmpty, "no row should have been unreadable: \(opened.db.skipped)")
    }

    @Test("the fields the Overview actually uses survive the crossing")
    func fieldsSurvive() throws {
        let f = Self.fixture
        let db = try DeviceStore.decode(portableFile: try Self.portableFileBytes(),
                                        passphrase: f.portable.passphrase).db
        let profile = try #require(db.profile)
        // The fixture profile predates fixed_expenses and carries rent/gym/phone.
        let budget = Budget(profile: profile)
        #expect(budget.income == 3200)
        #expect(budget.cycleDay == 28)
        #expect(budget.fixed == 890 + 39 + 25, "the legacy three fields have to add up")
        #expect(budget.investGoal == 400)
        #expect(budget.ccBudget == 3200 - 954 - 400)
        // Deliberately hostile strings in the fixture: non-ASCII, an emoji with a
        // surrogate pair, a quote, a backslash and an embedded newline.
        let merchants = db.transactions.map(\.merchant)
        #expect(merchants.contains("Café Größenwahn"))
        #expect(merchants.contains(#"BILLA "Plus" \ Wien"#))
        #expect(merchants.contains { $0.hasPrefix("☕️") })
        #expect(merchants.contains { $0.contains("\n") })
        #expect(db.transactions.contains { $0.excluded == true }, "the excluded flag has to survive")
    }

    @Test("the bank connection carries both of its dates across")
    func bankConnectionSurvives() throws {
        let db = try DeviceStore.decode(portableFile: try Self.portableFileBytes(),
                                        passphrase: Self.fixture.portable.passphrase).db
        let bank = try #require(db.bankConnections.first)
        #expect(bank.bankName == "Erste Bank")
        #expect(bank.lastSynced == "2026-08-30T07:15:00.000Z", "how old the number is")
        #expect(bank.validUntil == "2026-09-12T00:00:00.000Z", "when the bank stops answering")
        // and both dates are READ, not merely stored: one dates the hero, the
        // other raises the consent banner above it.
        let now = try #require(Vectors.instant("2026-09-06T10:00:00Z"))
        let fresh = { (at: Date) in
            Freshness.evaluate(transactions: db.transactions, banks: db.bankConnections, now: at)
        }
        // D1's bank boundary is "past 7 days", so a sync exactly 7 days old is
        // still current. A day later it is not.
        #expect(fresh(now).state == .fresh)
        #expect(fresh(now.addingTimeInterval(86_400)).state == .stale)
        let consent = try #require(Consent.evaluate(banks: db.bankConnections, now: now))
        #expect(consent.state == .warning)
        #expect(consent.days == 6)
        #expect(consent.bank == "Erste Bank")
    }

    @Test("custom categories reach the total, or their spend disappears")
    func customCategoriesAreSummed() throws {
        let db = try DeviceStore.decode(portableFile: try Self.portableFileBytes(),
                                        passphrase: Self.fixture.portable.passphrase).db
        #expect(db.categoryKeys.count == Categories.builtIn.count + db.customCategories.count)
        for k in Categories.builtIn { #expect(db.categoryKeys.contains(k)) }
        // 'residence permit' left the built-in set on 2026-09-05 and comes back
        // here as what it always was: one person's custom category.
        #expect(db.categoryKeys.contains("residence_permit"))
        #expect(!Categories.builtIn.contains("residence_permit"))

        // and the fixture has real spend in it, so the concatenation is load-bearing
        let bounds = CycleBounds(start: CalendarDay(iso: "2026-08-28")!, end: CalendarDay(iso: "2026-09-27")!)
        let budget = Budget(profile: try #require(db.profile))
        let builtInOnly = Cycle.totals(transactions: db.transactions, income: [], bounds: bounds, budget: budget)
        let withCustom = Cycle.totals(transactions: db.transactions, income: [], bounds: bounds,
                                      budget: budget, categoryKeys: db.categoryKeys)
        #expect(withCustom.spent - builtInOnly.spent == 140,
                "the €140 in a custom category is exactly what summing built-ins alone loses")

    }

    @Test("a device-sealed v1 backup does NOT open with a passphrase")
    func v1IsNotPortable() throws {
        // This is the property the import screen's warning is about: the ordinary
        // "Encrypted backup" export cannot be opened anywhere but its own device.
        let v1 = try JSONEncoder().encode(Self.fixture.store)
        #expect(throws: JadeStore.StoreError.decryptionFailed) {
            _ = try DeviceStore.decode(portableFile: v1, passphrase: Self.fixture.portable.passphrase)
        }
    }

    @Test("something that is not an envelope at all is refused as malformed")
    func junkIsRefused() {
        #expect(throws: (any Error).self) {
            _ = try DeviceStore.decode(portableFile: Data("hello".utf8), passphrase: "x")
        }
    }

    // Everything that touches the store FILE or the Keychain lives in
    // DeviceStoreTests, serialized. Nothing in this suite writes to the device,
    // which is what lets it run in parallel with anything else.

    @Test("the model the screen draws is built from the real store")
    func modelFromStore() throws {
        let f = Self.fixture
        let db = try DeviceStore.decode(portableFile: try Self.portableFileBytes(),
                                        passphrase: f.portable.passphrase).db
        // The fixture's transactions are dated August 2026 and the cycle day is 28.
        let model = try #require(OverviewModel(db: db, today: CalendarDay(iso: "2026-08-30")!,
                                               now: Date(timeIntervalSince1970: 1_787_000_000)))
        #expect(model.budget.viewBudget == 3200 - 954 - 400)
        #expect(model.days.isCurrent)
        #expect(model.days.start.iso == "2026-08-28", "cycle day 28, so the window opened on the 28th")
        // one of the four fixture rows is excluded, and one is income miscoded as a
        // transaction with a category not in CATS — neither should be spent
        // the only fixture row inside this window and in a known category is the
        // €140 custom-category one — and it is counted, because the model passes
        // the store's own key list through
        #expect(model.totals.spent == 140)
    }

    @Test("a store with no profile yields no model rather than a confident zero")
    func noProfileNoModel() throws {
        let empty = Data(#"{"profiles":[],"transactions":[]}"#.utf8)
        let db = try JadeDB(plaintext: empty)
        #expect(OverviewModel(db: db) == nil)
    }

    @Test("one unreadable row is skipped and counted, not fatal")
    func malformedRowsAreCounted() throws {
        let mixed = Data(#"""
        {"profiles":[{"income":100,"invest_goal":0,"cycle_day":1}],
         "transactions":[{"id":"a","date":"2026-09-01","amount":5,"category":"groceries","merchant":"ok"},
                         {"id":"b","amount":"not a number"}]}
        """#.utf8)
        let db = try JadeDB(plaintext: mixed)
        #expect(db.transactions.count == 1)
        #expect(db.skipped["transactions"] == 1, "the count has to reach the UI, not vanish")
    }
}
