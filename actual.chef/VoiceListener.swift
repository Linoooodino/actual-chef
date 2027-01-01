//
//  VoiceListener.swift
//  MyApp
//
//  Live, on-device speech-to-text for the Cook tab (Speech framework, SpeechAnalyzer).
//

import SwiftUI
import Speech
import AVFoundation

@Observable
final class VoiceListener {
    /// Text that won't change any more.
    private(set) var finalText = ""
    /// The current guess for what's being said right now; it updates as you talk.
    private(set) var liveText = ""
    private(set) var isListening = false
    /// How loud you're talking right now, 0 (quiet) to 1 (loud). Drives the orb and the edge glow.
    private(set) var level: Double = 0
    private(set) var isPreparing = false
    var errorMessage: String?

    var transcript: String {
        [finalText, liveText].filter { !$0.isEmpty }.joined(separator: " ")
    }

    private var analyzer: SpeechAnalyzer?
    private var capture: CaptureBox?
    private var resultsTask: Task<Void, Never>?
    private var meterTask: Task<Void, Never>?

    func toggle() async {
        if isListening { await stop() } else { await start() }
    }

    func start() async {
        guard !isListening, !isPreparing else { return }
        errorMessage = nil
        isPreparing = true
        defer { isPreparing = false }

        guard await AVCaptureDevice.requestAccess(for: .audio) else {
            errorMessage = "Chef needs the microphone to listen. You can allow it in Settings."
            return
        }
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale.current) else {
            errorMessage = "Voice isn't available in your language yet. You can type instead."
            return
        }
        let transcriber = SpeechTranscriber(locale: locale, preset: .progressiveTranscription)

        do {
            // The speech model is downloaded once, the first time it's used.
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                try await request.downloadAndInstall()
            }
            guard let microphone = AVCaptureDevice.default(.microphone, for: .audio, position: .unspecified) else {
                errorMessage = "No microphone found."
                return
            }
            let provider = try await CaptureInputSequenceProvider.providerWithSession(
                from: microphone, compatibleWith: [transcriber])
            let analyzer = SpeechAnalyzer(modules: [transcriber])

            resultsTask = Task { [weak self] in
                do {
                    for try await result in transcriber.results {
                        self?.receive(String(result.text.characters), isFinal: result.isFinal)
                    }
                } catch {
                    print("Speech results ended:", error)
                }
            }
            try await analyzer.start(inputSequence: provider.analyzerInputs)

            let capture = CaptureBox(session: provider.captureSession)
            await capture.start()
            self.analyzer = analyzer
            self.capture = capture
            isListening = true
            startMetering(provider.captureSession)
        } catch {
            print("VoiceListener failed:", error)
            errorMessage = "Chef couldn't start listening. You can type instead."
            resultsTask?.cancel()
        }
    }

    func stop() async {
        guard isListening else { return }
        isListening = false
        meterTask?.cancel()
        meterTask = nil
        level = 0
        await capture?.stop()
        try? await analyzer?.finalizeAndFinishThroughEndOfInput()
        // Give the last result a moment to arrive before the task is dropped.
        await resultsTask?.value
        capture = nil
        analyzer = nil
        resultsTask = nil
        // Anything still "live" now counts as final.
        if !liveText.isEmpty { finalText = transcript; liveText = "" }
    }

    /// Reads the microphone's loudness 20 times a second while listening. Nothing is recorded or kept.
    private func startMetering(_ session: AVCaptureSession) {
        meterTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                let decibels = session.connections.flatMap(\.audioChannels).map(\.averagePowerLevel).max() ?? -160
                self?.level = VoiceLevel.normalized(decibels: decibels)
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    /// Set after a command, so later updates of the same phrase ("…next") don't trigger it again.
    private var skippingPhrase = false

    /// Clears the text. With `skipCurrentPhrase`, the rest of the sentence being spoken is ignored too.
    func reset(skipCurrentPhrase: Bool = false) {
        finalText = ""
        liveText = ""
        skippingPhrase = skipCurrentPhrase && isListening
    }

    private func receive(_ text: String, isFinal: Bool) {
        if skippingPhrase {
            if isFinal { skippingPhrase = false }
            return
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if isFinal {
            if !trimmed.isEmpty { finalText = finalText.isEmpty ? trimmed : finalText + " " + trimmed }
            liveText = ""
        } else {
            liveText = trimmed
        }
    }
}

/// Starting and stopping a capture session blocks, so it runs off the main thread.
private actor CaptureBox {
    private let session: AVCaptureSession
    init(session: AVCaptureSession) { self.session = session }
    func start() { session.startRunning() }
    func stop() { session.stopRunning() }
}

/// Turns the microphone's loudness in decibels into 0…1. Room noise (about -50 dB) is 0,
/// normal talking close to the phone is around 0.5 to 0.8.
enum VoiceLevel {
    static func normalized(decibels: Float) -> Double {
        guard decibels.isFinite else { return 0 }
        return min(max((Double(decibels) + 50) / 45, 0), 1)
    }
}

/// What Chef says back after you talk, shown as a caption and (unless coaching is "Quiet") spoken.
enum ChefReply {
    static let didntCatch = "I didn't catch that. Tap the mic and try again."
    static let thinking = "Got it. Let me put a plan together."

    static func planReady(title: String, steps: Int) -> String {
        let dish = title.trimmingCharacters(in: .whitespaces)
        let count = steps == 1 ? "1 step" : "\(steps) steps"
        return dish.isEmpty ? "Here's your plan: \(count)." : "Here's \(dish): \(count). Tap Start cooking when you're ready."
    }
}
