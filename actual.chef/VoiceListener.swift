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
    /// The language Chef is listening in right now, e.g. "de-DE". Replies and the voice follow it.
    private(set) var languageCode = "en-US"

    var transcript: String {
        [finalText, liveText].filter { !$0.isEmpty }.joined(separator: " ")
    }

    private var analyzer: SpeechAnalyzer?
    private var capture: CaptureBox?
    private var resultsTask: Task<Void, Never>?
    private var meterTask: Task<Void, Never>?

    /// Starts listening in the language you chose ("" = automatic, "en" or "de").
    func start(language choice: String = "") async {
        guard !isListening, !isPreparing else { return }
        errorMessage = nil
        isPreparing = true
        defer { isPreparing = false }

        guard await AVCaptureDevice.requestAccess(for: .audio) else {
            errorMessage = "Chef needs the microphone to listen. You can allow it in Settings."
            return
        }
        let wanted = Locale(identifier: ListenLanguage.resolve(choice: choice, preferred: Locale.preferredLanguages))
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: wanted) else {
            errorMessage = "Chef can't listen in \(ListenLanguage.name(of: wanted.identifier)) on this iPhone yet. You can type instead."
            return
        }
        languageCode = locale.identifier(.bcp47)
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
            ChefAudio.micIsOn = true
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
        ChefAudio.micIsOn = false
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

/// Which language Chef listens in. Kept apart so it can be tested.
enum ListenLanguage {
    /// The languages you can pick. "" means automatic: the first of your iPhone's languages that Chef knows.
    static let choices: [(id: String, name: String)] = [("", "Automatic"), ("en", "English"), ("de", "Deutsch")]

    /// A language code like "de-DE" or "en-GB" for the speech recogniser.
    static func resolve(choice: String, preferred: [String]) -> String {
        let known = ["en", "de"]
        if known.contains(choice) {
            // Keep your region if one of your iPhone languages matches ("en-GB" stays British).
            return preferred.first { code(of: $0) == choice } ?? (choice == "de" ? "de-DE" : "en-US")
        }
        return preferred.first { known.contains(code(of: $0)) } ?? "en-US"
    }

    /// "de-DE" → "de".
    static func code(of identifier: String) -> String {
        String(identifier.prefix { $0 != "-" && $0 != "_" }).lowercased()
    }

    static func name(of identifier: String) -> String {
        code(of: identifier) == "de" ? "Deutsch" : "English"
    }
}

/// Shared audio state between listening and speaking.
enum ChefAudio {
    /// True while the microphone is on. Chef's voice then plays through the microphone setup instead of
    /// switching the iPhone to playback only.
    static var micIsOn = false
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

    /// Without Apple Intelligence the Sous chef can't answer, but keeps every word.
    static func kept(language: String) -> String {
        ListenLanguage.code(of: language) == "de"
            ? "Hab ich. Erzähl weiter, oder tipp auf Make a plan."
            : "Got it. Keep talking, or tap Make a plan."
    }

    static func planReady(title: String, steps: Int) -> String {
        let dish = title.trimmingCharacters(in: .whitespaces)
        let count = steps == 1 ? "1 step" : "\(steps) steps"
        return dish.isEmpty ? "Here's your plan: \(count)." : "Here's \(dish): \(count). Tap Start cooking when you're ready."
    }
}
