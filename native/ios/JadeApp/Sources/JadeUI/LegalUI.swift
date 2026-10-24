import SwiftUI

/// H1 — the privacy policy and terms, rendered from `Legal/legal.json`, which
/// `scratchpad/gen_legal_json.mjs` extracts from web/privacy.html and web/terms.html (one text;
/// `--check` fails when they drift). Rendered natively, never in a web view: the web pages load
/// fonts from Google, and reading a privacy policy must not tell a third party who read it.
struct LegalPage: Decodable {
    struct Block: Decodable { let h: String?, p: String?, li: String? }
    let title: String, sub: String
    let blocks: [Block]

    enum Kind: String { case privacy, terms }
    static func load(_ k: Kind) -> LegalPage? {
        guard let url = Bundle.module.url(forResource: "legal", withExtension: "json", subdirectory: "Legal"),
              let data = try? Data(contentsOf: url),
              let all = try? JSONDecoder().decode([String: LegalPageOrString].self, from: data),
              case .page(let p)? = all[k.rawValue] else { return nil }
        return p
    }
}

/// The file also carries a `generated` string beside the two pages.
private enum LegalPageOrString: Decodable {
    case page(LegalPage), other
    init(from d: Decoder) throws { self = (try? .page(LegalPage(from: d))) ?? .other }
}

struct LegalScreen: View {
    let kind: LegalPage.Kind
    var body: some View {
        ScrollView {
            if let page = LegalPage.load(kind) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(page.sub).font(.jade(size: 12.5)).foregroundStyle(Jade.ink3)
                    ForEach(Array(page.blocks.enumerated()), id: \.offset) { _, b in
                        if let h = b.h {
                            Text(h).font(.jade(size: 17, weight: .bold)).foregroundStyle(Jade.ink).padding(.top, 8)
                        } else if let p = b.p ?? b.li {
                            Text((try? AttributedString(markdown: (b.li != nil ? "• " : "") + p)) ?? AttributedString(p))
                                .font(.jade(size: 14.5)).foregroundStyle(Jade.ink2).tint(Jade.accent).lineSpacing(3)
                        }
                    }
                }
                .padding(20)
                .navigationTitle(page.title)
            }
        }
        .background(Jade.bg)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}
