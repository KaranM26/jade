import Foundation
import Capacitor

// The JS door to on-device AI — Phase 1.5.
//
// Kept separate from WidgetBridgePlugin because they answer to different things: that
// one is a storage bridge for extensions, this one is inference. They share nothing.
//
// The contract is deliberately identical to the `suggest-treat` edge function's, so
// app.html can try this first and fall back with the same handling either way. Anything
// this returns is still sanitised in JS (web/app.html, the `clean` object) — the model
// is never trusted about shapes or ranges regardless of where it ran.
@objc(OnDeviceAIPlugin)
public class OnDeviceAIPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "OnDeviceAIPlugin"
    public let jsName = "OnDeviceAI"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "availability", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "suggestTreat", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "categorize", returnType: CAPPluginReturnPromise)
    ]

    private let backend: JadeLanguageBackend = OnDeviceLanguage()

    // JS asks once and routes accordingly. `reason` is a stable token, not user-facing
    // copy — the app already owns its own wording and its own translations.
    @objc func availability(_ call: CAPPluginCall) {
        switch backend.availability {
        case .available:
            call.resolve(["available": true, "reason": ""])
        case .unavailable(let reason):
            call.resolve(["available": false, "reason": reason])
        }
    }

    @objc func suggestTreat(_ call: CAPPluginCall) {
        // Clamped exactly as the edge function clamps: cap 1...10, surplus 0...5000,
        // 3-letter currency, at most 20 merchants of at most 60 characters. Same limits
        // in both paths means the model sees the same thing wherever it runs.
        let cap = min(10, max(1, call.getDouble("cap") ?? 0))
        let surplus = min(5000, max(0, call.getInt("surplus") ?? 0))
        let currency = String((call.getString("currency") ?? "EUR").prefix(3))
        let german = (call.getString("lang") ?? "en") == "de"

        let raw = call.getArray("merchants", JSObject.self) ?? []
        let merchants: [(merchant: String, category: String)] = raw.prefix(20).compactMap { row in
            guard let name = row["merchant"] as? String else { return nil }
            let trimmed = String(name.prefix(60)).trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { return nil }
            let cat = row["category"] as? String ?? "other"
            return (merchant: trimmed, category: cat)
        }

        guard !merchants.isEmpty else {
            call.resolve(["treat": NSNull()])
            return
        }

        let request = TreatRequest(
            surplus: surplus, cap: cap, currency: currency,
            merchants: merchants, german: german
        )

        Task {
            do {
                guard let t = try await backend.suggestTreat(request) else {
                    call.resolve(["treat": NSNull()])
                    return
                }
                call.resolve(["treat": [
                    "treat": t.treat,
                    "emoji": t.emoji,
                    "est_price": t.estPrice,
                    "reason": t.reason,
                    "category": t.category.rawValue
                ]])
            } catch {
                // A refusal, a context overflow or a cold model are all "no treat this
                // time" as far as the user is concerned. Rejecting lets JS fall back to
                // the edge function rather than showing nothing.
                call.reject("on-device suggestion failed: \(error.localizedDescription)")
            }
        }
    }

    // Phase B. JS calls this in small chunks so it can show real progress and so no single
    // call runs long; the plugin caps the chunk again rather than trusting the caller.
    //
    // Partial answers are the CONTRACT, not a failure: whatever comes back is applied
    // locally, and JS sends only the merchants that are still missing to the edge
    // function. That is what makes this shippable before the local model is good at every
    // merchant — it can be right about IKEA and silent about "SumUp *4471".
    @objc func categorize(_ call: CAPPluginCall) {
        let rawCats = call.getArray("categories", JSObject.self) ?? []
        let categories: [CategorizeRequest.Category] = rawCats.prefix(40).compactMap { row in
            guard let key = (row["key"] as? String)?.trimmingCharacters(in: .whitespaces),
                  !key.isEmpty else { return nil }
            let label = (row["label"] as? String) ?? key
            return .init(key: String(key.prefix(40)), label: String(label.prefix(40)))
        }
        guard !categories.isEmpty else {
            call.resolve(["results": []])
            return
        }

        // 40 is a ceiling on how long one call can run, not a batch size — the model still
        // sees one merchant at a time. JS chunks smaller than this.
        let rawMerchants = call.getArray("merchants", JSObject.self) ?? []
        let merchants: [CategorizeRequest.Merchant] = rawMerchants.prefix(40).compactMap { row in
            guard let idx = row["i"] as? Int else { return nil }
            guard let name = row["name"] as? String else { return nil }
            let trimmed = String(name.prefix(80)).trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { return nil }
            let amount = (row["amount"] as? NSNumber)?.doubleValue
            return .init(i: idx, name: trimmed, incoming: (row["side"] as? String) == "CRDT", amount: amount)
        }
        guard !merchants.isEmpty else {
            call.resolve(["results": []])
            return
        }

        let country = call.getString("country").map { String($0.prefix(60)) }
        let fixed = (call.getArray("fixed_expenses", JSObject.self) ?? []).prefix(12).compactMap { row -> String? in
            guard let l = (row["label"] as? String)?.trimmingCharacters(in: .whitespaces), !l.isEmpty
            else { return nil }
            return String(l.prefix(40))
        }
        // The edge function takes 80 examples; a 4K window cannot. Twelve is enough to
        // anchor consistency and still leaves most of the window for the answer.
        let examples = (call.getArray("examples", JSObject.self) ?? []).prefix(12).compactMap { row -> CategorizeRequest.Example? in
            guard let m = row["merchant"] as? String, let c = row["category"] as? String,
                  !m.isEmpty, !c.isEmpty else { return nil }
            return .init(merchant: String(m.prefix(60)), category: String(c.prefix(40)))
        }

        let request = CategorizeRequest(
            merchants: merchants, categories: categories, country: country,
            fixedExpenses: Array(fixed), examples: Array(examples)
        )

        Task {
            do {
                let rows = try await backend.categorize(request)
                call.resolve(["results": rows.map { ["i": $0.i, "category": $0.category, "type": $0.type] }])
            } catch {
                // Nothing local worked. Resolving empty rather than rejecting keeps the
                // JS path identical to "the model classified none of them" — one branch,
                // not two, and the edge function picks the whole chunk up either way.
                call.resolve(["results": []])
            }
        }
    }
}
