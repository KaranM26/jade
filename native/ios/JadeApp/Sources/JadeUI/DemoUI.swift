import SwiftUI
import JadeCore

/// A4 — the way into the demo and the way out. The demo itself is `JadeCore/Demo.swift`.

extension EnvironmentValues {
    /// Set by the root on the onboarding welcome; nil anywhere else, which hides the entry.
    @Entry var startDemo: (() -> Void)?
}

/// "Try it with sample data", under the welcome's import link.
struct DemoEntryButton: View {
    /// The login screen's second button; elsewhere a plain link.
    var outlined = false
    @Environment(\.startDemo) private var startDemo
    var body: some View {
        if let startDemo {
            if outlined {
                Button(action: startDemo) {
                    Text("Try it first, no account").font(.jade(size: 15.5, weight: .semibold)).foregroundStyle(Jade.accent)
                        .frame(maxWidth: .infinity).frame(height: 50)
                        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(Jade.accent.opacity(0.45), lineWidth: 1.2))
                        .contentShape(Rectangle())
                }
            } else {
                Button("Try it with sample data", action: startDemo)
                    .font(.jade(size: 14, weight: .medium)).foregroundStyle(Jade.ink2)
            }
        }
    }
}

/// On top of every tab while the demo runs: what this is, and the one way back out. The web's
/// demo controls (`demoPanelHTML`) live in its menu: the cycle story replays here; onboarding
/// replays by leaving, which lands on the welcome.
struct DemoBanner: View {
    let onStory: () -> Void
    let onLeave: () -> Void
    var body: some View {
        HStack(spacing: 8) {
            Text("DEMO").font(.jade(size: 11, weight: .bold)).tracking(0.6)
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(Jade.warn.opacity(0.18), in: Capsule())
            Text("Sample data, nothing saved")
                .font(.jade(size: 12, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            Button("Leave the demo", action: onLeave)
                .font(.jade(size: 12, weight: .semibold)).foregroundStyle(Jade.accent)
            Menu {
                Button("Play the cycle story", systemImage: "calendar", action: onStory)
            } label: {
                Image(systemName: "ellipsis.circle").font(.jade(size: 15)).foregroundStyle(Jade.accent)
            }
            .accessibilityLabel("Demo controls")
        }
        .foregroundStyle(Jade.warn)
        .padding(.horizontal, 16).padding(.vertical, 7)
        .frame(maxWidth: .infinity)
        .background(Jade.warn.opacity(0.10))
        .accessibilityElement(children: .contain)
    }
}

extension MarketCache {
    /// Leaving the demo: its canned prices, reads and headlines must not show against real holdings.
    func forgetDemo() {
        series = [:]; fund = [:]; quotes = [:]; reads = [:]; news = [:]; discover = nil; searches = [:]
    }
}
