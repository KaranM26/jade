// swift-tools-version: 6.2
import PackageDescription

// Phase 2 of PLAN_2026-08-12_native_ios.md — the native iOS app, screen by screen.
//
// Two targets, split on one line: JadeCore holds every decision the app makes
// about money and takes no view on how it looks; JadeUI holds SwiftUI and takes
// no view on what the numbers mean.
//
// That split is not tidiness. JadeCore is a PORT of logic that already runs in
// web/app.html, and it is checked against vectors generated from that file
// (scratchpad/gen_hero_vectors.mjs). Keeping it free of SwiftUI is what lets
// those tests run on the Mac with `swift test` — no simulator, no device, and
// no Apple Developer account, exactly as JadeStore does.
//
// macOS is listed for that reason alone. iOS 26.1 is the floor: 26 is what the
// Capacitor target was moved to in Phase 0.3 and what FoundationModels needs,
// and 26.1 adds `tabViewBottomAccessory(isEnabled:)`, which the Ask bar needs
// to show on some tabs only (Flow 05 §3, decided 2026-10-21).
let package = Package(
    name: "JadeApp",
    platforms: [.iOS("26.1"), .macOS(.v26)],
    products: [
        .library(name: "JadeCore", targets: ["JadeCore"]),
        .library(name: "JadeUI", targets: ["JadeUI"]),
    ],
    // Phase 0.1's store package, reused rather than reimplemented: it is already
    // proven byte-compatible with the web build's envelope in both directions.
    dependencies: [.package(path: "../JadeStore")],
    targets: [
        .target(name: "JadeCore", dependencies: [.product(name: "JadeStore", package: "JadeStore")]),
        .target(name: "JadeUI", dependencies: ["JadeCore", .product(name: "JadeStore", package: "JadeStore")], resources: [.copy("Fonts"), .copy("Legal")]),
        .testTarget(
            name: "JadeCoreTests",
            dependencies: ["JadeCore"],
            resources: [.copy("hero_vectors.json"), .copy("migration_vectors.json"), .copy("classify_vectors.json"), .copy("context_vectors.json"), .copy("history_vectors.json"), .copy("onboarding_vectors.json"), .copy("import_vectors.json"), .copy("sample.xlsx"), .copy("credits.csv"), .copy("umsatzliste.csv"), .copy("receipt_vectors.json"), .copy("recap_vectors.json"), .copy("history_charts_vectors.json"), .copy("pace_vectors.json"), .copy("insights_vectors.json"), .copy("custom_cat_vectors.json"), .copy("modules_vectors.json"), .copy("plan_vectors.json"), .copy("subs_vectors.json"), .copy("savings_vectors.json"), .copy("shop_vectors.json"), .copy("portfolio_vectors.json"), .copy("watch_vectors.json"), .copy("stock_vectors.json"), .copy("pt_vectors.json"), .copy("notif_vectors.json"), .copy("fx_vectors.json"), .copy("merchant_groups_vectors.json"), .copy("demo_vectors.json"), .copy("receipt_items_vectors.json"), .copy("login_tree_vectors.json"), .copy("ledger-v1.json")]
        ),
    ]
)
