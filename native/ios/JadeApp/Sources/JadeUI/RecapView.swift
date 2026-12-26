import SwiftUI
import JadeCore

/// Flow 06 — the recap: one fact per card, full screen, the dots filling on a timer so it
/// plays rather than waits. Each card gets time to be read (`StoryPace`) and the whole can be
/// paused; a pause holds across cards. Tap right for next, left for back. Skip or the last card's
/// button both count as seen. NO share button — the numbers stay on the device.
struct RecapView: View {
    let cards: [RecapCard]
    let mood: Int?
    /// D8: card 1's optional prose (nil until it lands, and for good when gated or offline).
    var prose: String? = nil
    /// D8: the harvest on the streak card, nil when there is nothing to bank.
    var harvest: Recap.Harvest? = nil
    /// The person's own savings health, so the harvest falls on their tree.
    var treeH = 0.85
    let onMood: (Int) -> Void
    let onDone: () -> Void

    @State private var i = 0
    @State private var fill = 0.0
    @State private var paused = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.dynamicTypeSize) private var size
    /// Walk finding 8: at the largest text the card scrolls under fixed controls and nothing is timed.
    private var big: Bool { size.isAccessibilitySize }

    private var card: RecapCard { cards[min(i, cards.count - 1)] }
    private var last: Bool { i >= cards.count - 1 }
    /// Never past the last card; Reduce Motion and VoiceOver get no timer at all.
    private var timed: Bool { !last && !reduceMotion && !voiceOver && !big }
    private var seconds: Double {
        var t = [card.big, card.line, card.sub]
        if card.kind == .verdict, let prose { t.append(prose) }
        if card.kind == .streak, let harvest { t.append(harvest.line) }
        return StoryPace.card(t)
    }

    var body: some View {
        if cards.isEmpty { Color.clear.onAppear(perform: onDone) } else { content }
    }

    private var content: some View {
        ZStack {
            Jade.bg.ignoresSafeArea()
            tint.opacity(0.13).ignoresSafeArea()
            // tap zones under the content: a third for back, the rest for next
            GeometryReader { g in
                Color.clear.contentShape(Rectangle())
                    .onTapGesture { p in p.x < g.size.width / 3 ? back() : next() }
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    ForEach(cards.indices, id: \.self) { k in
                        Capsule().fill(Jade.ink.opacity(0.15)).frame(height: 3)
                            .overlay(alignment: .leading) {
                                GeometryReader { g in
                                    Capsule().fill(Jade.ink).frame(width: g.size.width * (k < i ? 1 : k == i ? (timed ? fill : 1) : 0))
                                }
                            }
                    }
                }
                .accessibilityElement()
                .accessibilityLabel(String(localized: "Card \(i + 1) of \(cards.count)"))
                HStack {
                    if timed { StoryPauseButton(paused: $paused) }
                    Spacer()
                    Button("Skip", action: onDone).font(.jade(size: 15, weight: .medium)).foregroundStyle(Jade.ink2)
                        .padding(.vertical, 10)
                }
                .frame(minHeight: 44)
                if big {
                    ScrollView { VStack(alignment: .leading, spacing: 0) { cardBody }.frame(maxWidth: .infinity, alignment: .leading) }
                        .scrollBounceBehavior(.basedOnSize)
                        .id(i)   // a new card opens at its top, not where the last one was scrolled to (Design 12-26)
                } else {
                    Spacer()
                    cardBody
                    Spacer()
                }
                if last {
                    Button(action: onDone) {
                        Text("Start the new cycle").font(.jade(size: 17, weight: .semibold)).foregroundStyle(Jade.onAccent)
                            .frame(maxWidth: .infinity).padding(.vertical, 16)
                            .background(Jade.accent, in: Capsule())
                    }
                } else if big {
                    // no timer here, and a tap on a scrolling card is a scroll: an explicit button moves on
                    Button(action: next) {
                        Text("Next").font(.jade(size: 17, weight: .semibold)).foregroundStyle(Jade.onAccent)
                            .frame(maxWidth: .infinity).padding(.vertical, 16)
                            .background(Jade.accent, in: Capsule())
                    }
                    .padding(.top, 8)
                } else {
                    Text("Tap to continue").font(.jade(size: 14)).foregroundStyle(Jade.ink3).frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 24).padding(.vertical, 12)
            .accessibilityElement(children: .contain)
            .accessibilityAction(named: String(localized: "Next")) { next() }
            .accessibilityAction(named: String(localized: "Previous")) { back() }
        }
        .animation(.easeOut(duration: 0.2), value: i)
        .animation(.easeOut(duration: 0.4), value: prose)
        .storyTimer(i, fill: $fill, seconds: seconds, running: timed && !paused) { next() }
    }

    @ViewBuilder private var cardBody: some View {
                if card.kind == .streak, let harvest { HarvestHead(harvest: harvest, h: treeH).padding(.bottom, 12) }
                Text(card.label.uppercased()).font(.jade(size: 13, weight: .semibold)).tracking(1).foregroundStyle(Jade.ink2)
                if card.kind == .mood {
                    HStack(spacing: 10) {
                        ForEach(Recap.moods, id: \.value) { m in
                            Button { onMood(m.value) } label: {
                                Text(m.face).font(.system(size: 34)).frame(width: 56, height: 56)
                                    .background(mood == m.value ? Jade.accent.opacity(0.18) : Jade.surface, in: Circle())
                                    .overlay(Circle().strokeBorder(mood == m.value ? Jade.accent : Jade.hairline, lineWidth: mood == m.value ? 2 : 1))
                            }
                            .accessibilityLabel(m.name)
                            .accessibilityAddTraits(mood == m.value ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 18)
                } else {
                    Text(card.big).font(.jade(size: 64, weight: .bold).monospacedDigit()).foregroundStyle(tint)
                        // a figure stays one line; words ("Miete & Wohnen") get two rather than an ellipsis
                        .minimumScaleFactor(0.4).lineLimit(card.big.contains(where: \.isLetter) ? 2 : 1).padding(.vertical, 8)
                }
                Text(card.line).font(.jade(size: 22, weight: .medium)).foregroundStyle(Jade.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if !card.sub.isEmpty {
                    Text(card.sub).font(.jade(size: 16)).foregroundStyle(Jade.ink2).padding(.top, 10)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if card.kind == .verdict, let prose {
                    Text(prose).font(.jade(size: 16)).foregroundStyle(Jade.ink2).padding(.top, 14)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity)
                }
                if card.kind == .streak, let harvest {
                    Text(harvest.line).font(.jade(size: 16, weight: .medium)).foregroundStyle(Jade.positive).padding(.top, 10)
                        .fixedSize(horizontal: false, vertical: true)
                }
    }

    // the bar empties in the same update that changes the card, or the next card would start full
    private func next() { if !last { fill = 0; i += 1 } }
    private func back() { if i > 0 { fill = 0; i -= 1 } }

    private var tint: Color {
        switch card.tone {
        case .pop: return Jade.positive
        case .bad: return Jade.negative
        case .info: return Jade.accent
        case .neutral: return Jade.ink
        }
    }
}

/// D8 — `harvestHtml`: the money tree with its coins dropping in. Visual only — no money moves.
private struct HarvestHead: View {
    let harvest: Recap.Harvest
    let h: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var landed = false

    var body: some View {
        ZStack(alignment: .top) {
            SavingsTreeView(h: h, height: 128).frame(width: 150)
            HStack(spacing: 6) {
                ForEach(0..<harvest.coins, id: \.self) { k in
                    Circle().fill(Color(hex: 0xE2B33C)).frame(width: 16, height: 16)
                        .overlay(Circle().strokeBorder(Color(hex: 0xB0852A), lineWidth: 1.5))
                        .overlay(Text(verbatim: "€").font(.system(size: 9, weight: .bold)).foregroundStyle(Color(hex: 0x8A6420)))
                        .offset(y: landed ? 0 : -40).opacity(landed ? 1 : 0)
                        .animation(reduceMotion ? nil : .spring(duration: 0.5).delay(0.15 + Double(k) * 0.22), value: landed)
                }
            }
            .offset(y: 96)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 120, alignment: .top)
        .onAppear { landed = true }
        .accessibilityElement()
        .accessibilityLabel(harvest.coins == 1 ? String(localized: "The money tree with 1 coin harvested") : String(localized: "The money tree with \(harvest.coins) coins harvested"))
    }
}

/// The web's `finly_recap_seen`: which closed cycle has been shown. A date, nothing
/// personal, so UserDefaults; cleared with the store.
enum RecapSeen {
    static let key = "finly_recap_seen"
    static var value: String? { UserDefaults.standard.string(forKey: key) }
    static func mark(_ start: String) { UserDefaults.standard.set(start, forKey: key) }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}

/// A recap ready to show: the closed cycle's start, its cards, and any answer already given.
struct PendingRecap: Identifiable {
    let id: String
    let cards: [RecapCard]
    var mood: Int?
    var prose: String? = nil
    var harvest: Recap.Harvest? = nil
    var treeH = 0.85
}

extension View {
    /// Full screen on the phone; a sheet on the Mac build that runs the tests, which has no cover.
    func recapCover<Item: Identifiable, C: View>(item: Binding<Item?>, @ViewBuilder content: @escaping (Item) -> C) -> some View {
        #if os(iOS)
        fullScreenCover(item: item, content: content)
        #else
        sheet(item: item, content: content)
        #endif
    }
}

private extension Color {
    init(hex: UInt32) { self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255) }
}
