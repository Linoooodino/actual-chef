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
    private(set) var isPreparing = false
    var errorMessage: String?

    var transcript: String {
        [finalText, liveText].filter { !$0.isEmpty }.joined(separator: " ")
    }

    private var analyzer: SpeechAnalyzer?
    private var capture: CaptureBox?
    private var resultsTask: Task<Void, Never>?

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
        } catch {
            print("VoiceListener failed:", error)
            errorMessage = "Chef couldn't start listening. You can type instead."
            resultsTask?.cancel()
        }
    }

    func stop() async {
        guard isListening else { return }
        isListening = false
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
