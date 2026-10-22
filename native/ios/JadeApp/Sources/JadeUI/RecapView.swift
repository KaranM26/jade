import SwiftUI
import JadeCore

/// Flow 06 — the recap: one fact per card, full screen, the dots filling on a timer so it
/// plays rather than waits. Tap right for next, left for back. Skip or the last card's
/// button both count as seen. NO share button — the numbers stay on the device.
struct RecapView: View {
    let cards: [RecapCard]
    let mood: Int?
    let onMood: (Int) -> Void
    let onDone: () -> Void

    static let seconds = 5.2
    @State private var i = 0
    @State private var fill: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var card: RecapCard { cards[min(i, cards.count - 1)] }
    private var last: Bool { i >= cards.count - 1 }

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
                                    Capsule().fill(Jade.ink).frame(width: g.size.width * (k < i ? 1 : k == i ? fill : 0))
                                }
                            }
                    }
                }
                .accessibilityHidden(true)
                HStack {
                    Spacer()
                    Button("Skip", action: onDone).font(.jade(size: 15, weight: .medium)).foregroundStyle(Jade.ink2)
                        .padding(.vertical, 10)
                }
                Spacer()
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
                        .minimumScaleFactor(0.4).lineLimit(1).padding(.vertical, 8)
                }
                Text(card.line).font(.jade(size: 22, weight: .medium)).foregroundStyle(Jade.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if !card.sub.isEmpty {
                    Text(card.sub).font(.jade(size: 16)).foregroundStyle(Jade.ink2).padding(.top, 10)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                if last {
                    Button(action: onDone) {
                        Text("Start the new cycle").font(.jade(size: 17, weight: .semibold)).foregroundStyle(Jade.onAccent)
                            .frame(maxWidth: .infinity).padding(.vertical, 16)
                            .background(Jade.accent, in: Capsule())
                    }
                } else {
                    Text("Tap to continue").font(.jade(size: 14)).foregroundStyle(Jade.ink3).frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 24).padding(.vertical, 12)
            .accessibilityElement(children: .contain)
            .accessibilityAction(named: "Next") { next() }
            .accessibilityAction(named: "Previous") { back() }
        }
        .animation(.easeOut(duration: 0.2), value: i)
        // auto-advance, never past the last card; reduced motion gets no timer at all
        .task(id: i) {
            // reset without animation, then start the fill a frame later: done in one frame the
            // two changes coalesce and the dot jumps straight to full
            var reset = Transaction(); reset.disablesAnimations = true
            withTransaction(reset) { fill = 0 }
            guard !last, !reduceMotion else { fill = 1; return }
            try? await Task.sleep(for: .milliseconds(30))
            withAnimation(.linear(duration: Self.seconds)) { fill = 1 }
            try? await Task.sleep(for: .seconds(Self.seconds))
            if !Task.isCancelled && !last { i += 1 }
        }
    }

    private func next() { if !last { i += 1 } }
    private func back() { if i > 0 { i -= 1 } }

    private var tint: Color {
        switch card.tone {
        case .pop: return Jade.positive
        case .bad: return Jade.negative
        case .info: return Jade.accent
        case .neutral: return Jade.ink
        }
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
