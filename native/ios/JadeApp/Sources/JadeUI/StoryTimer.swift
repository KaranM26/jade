import SwiftUI

/// The recap's and onboarding's clock. It counts up in small steps, not one long animation, so
/// pausing keeps its place, and so does a card whose text grows while it plays.
private struct StoryTimer<K: Hashable>: ViewModifier {
    let key: K
    @Binding var fill: Double
    let seconds: Double
    let running: Bool
    let done: () -> Void
    @Environment(\.scenePhase) private var phase

    private struct Run: Hashable { let key: K; let seconds: Double; let on: Bool }

    func body(content: Content) -> some View {
        // out of sight (a call, the app switcher) the story waits
        let on = running && phase != .background && phase != .inactive
        content.task(id: Run(key: key, seconds: seconds, on: on)) {
            guard on else { return }
            let clock = ContinuousClock()
            var last = clock.now
            while fill < 1 {
                do { try await Task.sleep(for: .milliseconds(33)) } catch { return }
                let now = clock.now
                fill = min(1, fill + min(0.25, (now - last) / .seconds(1)) / seconds)
                last = now
            }
            if !Task.isCancelled { done() }
        }
    }
}

extension View {
    func storyTimer<K: Hashable>(_ key: K, fill: Binding<Double>, seconds: Double, running: Bool, done: @escaping () -> Void) -> some View {
        modifier(StoryTimer(key: key, fill: fill, seconds: seconds, running: running, done: done))
    }
}

struct StoryPauseButton: View {
    @Binding var paused: Bool
    var body: some View {
        Button { paused.toggle() } label: {
            Image(systemName: paused ? "play.fill" : "pause.fill").font(.jade(size: 16, weight: .semibold)).foregroundStyle(Jade.ink)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(paused ? String(localized: "Resume the story") : String(localized: "Pause the story"))
    }
}
