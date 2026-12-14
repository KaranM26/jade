import SwiftUI
import AVFoundation
import Speech
import JadeCore
import os

/// D-founder-20 — speak to Jade. Speech becomes text ON THIS PHONE (SpeechAnalyzer +
/// SpeechTranscriber); no audio is ever sent anywhere. The words land in the Ask box and the
/// person sends them, so a misheard amount can never act by itself.
/// Stops on tap, or after ~2 s of quiet once something was said.
@MainActor @Observable
final class VoiceInput {
    enum Phase: Equatable { case idle, preparing, listening, failed(String) }
    private(set) var phase: Phase = .idle
    /// Everything heard so far: finished phrases plus the one still being heard.
    private(set) var text = ""
    /// 0…1, for the meter.
    private(set) var level: Float = 0

    private var finished = ""
    private var engine: AVAudioEngine?
    private var analyzer: SpeechAnalyzer?
    private var feed: AsyncStream<AnalyzerInput>.Continuation?
    private var results: Task<Void, Never>?
    private var heardAt: Date?
    private var startedAt = Date()

    var isActive: Bool { phase == .preparing || phase == .listening }

    func toggle() { isActive ? stop() : start() }

    func start() {
        guard !isActive else { return }
        text = ""; finished = ""; level = 0; heardAt = nil
        phase = .preparing
        Task { await begin() }
    }

    private func begin() async {
        guard await AVAudioApplication.requestRecordPermission() else {
            return fail(String(localized: "Microphone access is off. Turn it on in Settings to speak to \(Brand.name)."))
        }
        var found = await SpeechTranscriber.supportedLocale(equivalentTo: Locale.current)
        if found == nil { found = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en-US")) }
        guard let locale = found else {
            return fail(String(localized: "Speaking isn’t available in this language on this phone yet."))
        }
        let transcriber = SpeechTranscriber(locale: locale, preset: .progressiveTranscription)
        do {
            // the language model is downloaded once by the system, then works offline
            // the app first reserves the language (a small, system-managed slot), or the status check is refused
            let log = Logger(subsystem: "app.jade.mobile", category: "voice")
            let installed = await SpeechTranscriber.installedLocales.contains { $0.identifier == locale.identifier }
            if !installed {
                if await !AssetInventory.reservedLocales.contains(where: { $0.identifier == locale.identifier }) {
                    _ = try await AssetInventory.reserve(locale: locale)
                }
                if let req = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                    log.info("voice downloading \(locale.identifier, privacy: .public)")
                    try await req.downloadAndInstall()
                }
            }
            guard phase == .preparing else { return }   // stopped while it was getting ready
            let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber])
            let analyzer = SpeechAnalyzer(modules: [transcriber])
            try await analyzer.prepareToAnalyze(in: format)
            self.analyzer = analyzer

            results = Task { [weak self] in
                do {
                    for try await r in transcriber.results {
                        let said = String(r.text.characters)
                        await MainActor.run {
                            guard let self else { return }
                            if r.isFinal { self.finished = Self.join(self.finished, said); self.text = self.finished }
                            else { self.text = Self.join(self.finished, said) }
                            if !said.trimmingCharacters(in: .whitespaces).isEmpty { self.heardAt = Date() }
                        }
                    }
                } catch {}
            }

            #if os(iOS)
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            #endif
            let engine = AVAudioEngine()
            let input = engine.inputNode
            let natural = input.outputFormat(forBus: 0)
            let target = format ?? natural
            let converter = natural == target ? nil : AVAudioConverter(from: natural, to: target)
            let (stream, cont) = AsyncStream<AnalyzerInput>.makeStream()
            feed = cont
            // Built off the main actor: the tap runs on Core Audio's thread, and a main-actor closure
            // there trips Swift's isolation check and kills the app (seen on Karan's iPhone 2026-12-13).
            input.installTap(onBus: 0, bufferSize: 4096, format: natural,
                             block: Self.tap(feed: cont, converter: converter, target: target) { [weak self] level in
                                 Task { @MainActor in self?.tick(level) }
                             })
            engine.prepare()
            try engine.start()
            self.engine = engine
            startedAt = Date()
            phase = .listening
            try await analyzer.start(inputSequence: stream)
        } catch {
            Logger(subsystem: "app.jade.mobile", category: "voice").error("voice failed: \(String(describing: error), privacy: .public)")
            fail(String(localized: "\(Brand.name) couldn’t listen just now. Try again, or type your question."))
        }
    }

    func stop() {
        guard isActive else { return }
        phase = .idle; level = 0
        engine?.inputNode.removeTap(onBus: 0); engine?.stop(); engine = nil
        feed?.finish(); feed = nil
        let analyzer = self.analyzer; self.analyzer = nil
        Task {
            try? await analyzer?.finalizeAndFinishThroughEndOfInput()
            #if os(iOS)
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            #endif
        }
    }

    private func fail(_ message: String) {
        stop(); phase = .failed(message)
    }

    private func tick(_ l: Float) {
        guard phase == .listening else { return }
        level = l
        let now = Date()
        if l > 0.04, !text.isEmpty { heardAt = now }   // still talking: keep listening
        // quiet for 2 s after something was said, or nothing at all for 8 s
        if let h = heardAt, now.timeIntervalSince(h) > 2, !text.isEmpty { stop() }
        else if text.isEmpty, now.timeIntervalSince(startedAt) > 8 { stop() }
    }

    /// The audio callback, made in a nonisolated context so it carries no actor of its own.
    nonisolated private static func tap(feed: AsyncStream<AnalyzerInput>.Continuation, converter: AVAudioConverter?,
                                        target: AVAudioFormat, level: @escaping @Sendable (Float) -> Void) -> AVAudioNodeTapBlock {
        nonisolated(unsafe) let converter = converter
        nonisolated(unsafe) let target = target
        return { buf, _ in
            level(rms(buf))
            guard let out = convert(buf, converter, to: target) else { return }
            feed.yield(AnalyzerInput(buffer: out))
        }
    }

    nonisolated private static func join(_ a: String, _ b: String) -> String {
        let b = b.trimmingCharacters(in: .whitespaces)
        return a.isEmpty ? b : b.isEmpty ? a : a + " " + b
    }

    nonisolated private static func rms(_ buf: AVAudioPCMBuffer) -> Float {
        guard let d = buf.floatChannelData?[0], buf.frameLength > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<Int(buf.frameLength) { sum += d[i] * d[i] }
        return min(1, (sum / Float(buf.frameLength)).squareRoot() * 8)
    }

    nonisolated private static func convert(_ buf: AVAudioPCMBuffer, _ c: AVAudioConverter?, to f: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let c else { return buf }
        let cap = AVAudioFrameCount(Double(buf.frameLength) * f.sampleRate / buf.format.sampleRate) + 16
        guard let out = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: cap) else { return nil }
        nonisolated(unsafe) var fed = false
        var err: NSError?
        c.convert(to: out, error: &err) { _, status in
            if fed { status.pointee = .noDataNow; return nil }
            fed = true; status.pointee = .haveData; return buf
        }
        return err == nil ? out : nil
    }
}

/// The mic in the Ask box: tap to speak, tap again (or pause) to stop.
struct VoiceButton: View {
    let voice: VoiceInput
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        Button { voice.toggle() } label: {
            ZStack {
                if voice.phase == .listening && !reduce {
                    Circle().fill(Jade.accent.opacity(0.18))
                        .scaleEffect(1 + CGFloat(voice.level) * 0.6)
                        .animation(.easeOut(duration: 0.12), value: voice.level)
                }
                Image(systemName: voice.isActive ? "stop.fill" : "mic.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(voice.isActive ? Jade.onAccent : Jade.accent)
                    .frame(width: 34, height: 34)
                    .background(voice.isActive ? Jade.accent : Jade.surface, in: Circle())
            }
            .frame(width: 40, height: 40)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(voice.isActive ? Text("Stop listening") : Text("Speak to \(Brand.name)"))
    }
}
