//
//  ChefVoice.swift
//  Chef
//
//  Chef's spoken voice: picks the most natural voice on this iPhone, speaks sentence by sentence
//  with small pauses, and lets you pick a voice yourself, including your own Personal Voice.
//

import SwiftUI
import AVFoundation
import NaturalLanguage

/// Plain rules for choosing and pacing voices, kept apart so they can be tested.
enum VoiceRules {
    /// The old "Eloquence" voices (Eddy, Flo, Reed, Rocko, Sandy, Shelley, Grandma, Grandpa) and
    /// the novelty voices (Bells, Bubbles, Whisper…) sound like a 1990s computer, so Chef skips them.
    static func isRobotic(identifier: String, isNovelty: Bool) -> Bool {
        isNovelty || identifier.lowercased().contains("eloquence")
    }

    /// Higher is more natural: Personal Voice, then Premium, Enhanced, standard.
    static func rank(quality: AVSpeechSynthesisVoiceQuality, isPersonal: Bool) -> Int {
        if isPersonal { return 4 }
        return switch quality {
        case .premium: 3
        case .enhanced: 2
        default: 1
        }
    }

    /// Splits text into sentences so each gets its own small breath, like a person.
    static func sentences(_ text: String) -> [String] {
        var parts: [String] = []
        text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { sentence, _, _, _ in
            if let sentence {
                let trimmed = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { parts.append(trimmed) }
            }
        }
        return parts.isEmpty ? [text] : parts
    }

    /// Standard voices sound calmer a touch slower; Premium and Personal voices already have natural timing.
    static func rate(rank: Int) -> Float {
        rank >= 3 ? AVSpeechUtteranceDefaultSpeechRate : AVSpeechUtteranceDefaultSpeechRate * 0.95
    }
}

@MainActor final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = Speaker()
    private let synthesizer = AVSpeechSynthesizer()

    override init() {
        super.init()
        synthesizer.delegate = self
        // When you download a new voice in Settings, forget the old choice so Chef uses it.
        Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: AVSpeechSynthesizer.availableVoicesDidChangeNotification) {
                self?.voiceCache.removeAll()
            }
        }
    }

    /// True while Chef is talking, so hands-free mode doesn't hear its own voice as a command.
    var isSpeaking: Bool { synthesizer.isSpeaking }

    /// Stops talking straight away, e.g. when you start speaking to Chef.
    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
    }

    // MARK: Which voice

    /// A voice you picked yourself in "Choose a voice". Empty means automatic.
    private var chosenID: String { UserDefaults.standard.string(forKey: "voiceID") ?? "" }

    /// All natural-sounding English voices on this iPhone, best first.
    static func englishVoices() -> [AVSpeechSynthesisVoice] { voices(language: "en") }

    /// Natural-sounding voices for a language code like "en" or "de", best first.
    static func voices(language: String) -> [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix(language) }
            .filter { !VoiceRules.isRobotic(identifier: $0.identifier, isNovelty: $0.voiceTraits.contains(.isNoveltyVoice)) }
            .sorted { rank($0) != rank($1) ? rank($0) > rank($1) : $0.name < $1.name }
    }

    static func rank(_ voice: AVSpeechSynthesisVoice) -> Int {
        VoiceRules.rank(quality: voice.quality, isPersonal: voice.voiceTraits.contains(.isPersonalVoice))
    }

    /// The voice Chef will use: your pick if it's still installed, otherwise the best of that gender.
    func currentVoice(gender voice: String) -> AVSpeechSynthesisVoice? {
        let key = chosenID.isEmpty ? voice : chosenID
        if let cached = voiceCache[key] { return cached }
        let found = chosenID.isEmpty
            ? Self.bestVoice(male: voice == "male")
            : AVSpeechSynthesisVoice(identifier: chosenID) ?? Self.bestVoice(male: voice == "male")
        voiceCache[key] = found
        return found
    }

    /// The voice Chef uses, and whether a nicer one could be downloaded.
    func voiceInfo(for voice: String) -> (name: String, canImprove: Bool)? {
        guard let chosen = currentVoice(gender: voice) else { return nil }
        return (Self.label(chosen), Self.rank(chosen) < 3)
    }

    static func label(_ voice: AVSpeechSynthesisVoice) -> String {
        switch rank(voice) {
        case 4: "\(voice.name) (Personal Voice)"
        case 3: "\(voice.name) (Premium)"
        case 2: "\(voice.name) (Enhanced)"
        default: voice.name
        }
    }

    /// Looking up voices is slow, so remember the result.
    private var voiceCache: [String: AVSpeechSynthesisVoice?] = [:]

    /// The best-sounding English voice of that gender on this iPhone, in your English (UK, US…) if it's as good.
    private static func bestVoice(male: Bool, language: String = "en") -> AVSpeechSynthesisVoice? {
        let gender: AVSpeechSynthesisVoiceGender = male ? .male : .female
        let all = voices(language: language).filter { !$0.voiceTraits.contains(.isPersonalVoice) }
        let voices = all.filter { $0.gender == gender }
        guard let best = voices.first ?? all.first else { return nil }
        let local = voices.first { $0.language == AVSpeechSynthesisVoice.currentLanguageCode() }
        if let local, rank(local) == rank(best) { return local }
        return best
    }

    // MARK: Speaking

    private var lastUtterance: AVSpeechUtterance?

    /// Says `text`. With `language` (e.g. "de-DE") a voice of that language is used when it isn't English,
    /// so a German answer isn't read out with an English accent.
    /// Without `language` the text's own language is detected. `interrupt: false` waits for what's
    /// being said to finish instead of cutting it off.
    func say(_ text: String, voice: String, language: String = "", interrupt: Bool = true) {
        let code = language.isEmpty ? Self.detectLanguage(text) : ListenLanguage.code(of: language)
        if !code.isEmpty, code != "en" {
            let key = "\(code)-\(voice)"
            if voiceCache[key] == nil { voiceCache[key] = Self.bestVoice(male: voice == "male", language: code) }
            speak(text, with: voiceCache[key] ?? nil, interrupt: interrupt)
        } else {
            speak(text, with: currentVoice(gender: voice), interrupt: interrupt)
        }
    }

    /// "de", "en"… when the text is clearly in one language, otherwise "" (English voice).
    static func detectLanguage(_ text: String) -> String {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let best = recognizer.languageHypotheses(withMaximum: 1).first, best.value > 0.7 else { return "" }
        return best.key.rawValue
    }

    /// Plays a short sample, used by the voice picker.
    func preview(_ voice: AVSpeechSynthesisVoice) {
        speak("Hi chef. Shall we cook something nice tonight?", with: voice)
    }

    private func speak(_ text: String, with voice: AVSpeechSynthesisVoice?, interrupt: Bool = true) {
        // Don't talk inside Xcode previews.
        guard ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1" else { return }
        startAudio()
        if interrupt { synthesizer.stopSpeaking(at: .immediate) }
        let rank = voice.map(Self.rank) ?? 1
        // One sentence at a time with a short breath in between sounds far less like a machine.
        for sentence in VoiceRules.sentences(text) {
            let utterance = AVSpeechUtterance(string: sentence)
            utterance.voice = voice
            utterance.rate = VoiceRules.rate(rank: rank)
            utterance.postUtteranceDelay = 0.12
            synthesizer.speak(utterance)
            lastUtterance = utterance
        }
    }

    /// Without this, iOS treats Chef's voice like a game sound and mutes it when the phone is on silent.
    /// Your music gets quieter while Chef talks, then comes back.
    private func startAudio() {
        let session = AVAudioSession.sharedInstance()
        // While the mic is on, its setup already plays sound: leave it alone. Once the mic is off,
        // switch back to playback, otherwise Chef would speak quietly through the earpiece.
        guard !ChefAudio.micIsOn else { return }
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            if utterance === self.lastUtterance { self.stopAudio() }
        }
    }

    private func stopAudio() {
        let session = AVAudioSession.sharedInstance()
        guard !synthesizer.isSpeaking, session.category == .playback else { return }
        try? session.setActive(false, options: .notifyOthersOnDeactivation)   // your music gets loud again
    }

    /// Forget cached voices, e.g. after you pick one or allow Personal Voice.
    func refresh() { voiceCache.removeAll() }
}

/// Lists every natural English voice on this iPhone so you can hear them and pick one.
struct VoicePickerView: View {
    @AppStorage("voiceID") private var voiceID = ""
    @AppStorage("voice") private var gender = "female"
    @State private var voices: [AVSpeechSynthesisVoice] = []
    @State private var personalStatus = AVSpeechSynthesizer.personalVoiceAuthorizationStatus

    var body: some View {
        List {
            Section {
                row(title: "Automatic", detail: "Best \(gender) voice on this iPhone", isChosen: voiceID.isEmpty) {
                    choose("")
                }
            }
            Section {
                ForEach(voices.filter { Speaker.rank($0) == 4 }, id: \.identifier) { voiceRow($0) }
                personalVoiceButton
            } header: {
                Text("Personal Voice")
            } footer: {
                Text("A Personal Voice sounds like you. Make one in the iPhone's Settings › Accessibility › Personal Voice, then allow Chef to use it here.")
            }
            group("Premium", rank: 3)
            group("Enhanced", rank: 2)
            group("Standard", rank: 1)
            Section {
            } footer: {
                Text("Premium voices sound the most human. Download them for free in the iPhone's Settings › Accessibility › Spoken Content › Voices › English, for example Zoe or Evan (Premium). They appear here straight away.")
            }
        }
        .navigationTitle("Sous chef's voice")
        .task { await load() }
        .onDisappear { Speaker.shared.stop() }
    }

    @ViewBuilder private func group(_ title: String, rank: Int) -> some View {
        let list = voices.filter { Speaker.rank($0) == rank }
        if !list.isEmpty {
            Section(title) { ForEach(list, id: \.identifier) { voiceRow($0) } }
        }
    }

    private func voiceRow(_ voice: AVSpeechSynthesisVoice) -> some View {
        row(title: voice.name, detail: Self.accent(voice.language), isChosen: voiceID == voice.identifier) {
            choose(voice.identifier)
            Speaker.shared.preview(voice)
        } preview: {
            Speaker.shared.preview(voice)
        }
    }

    private func row(title: String, detail: String, isChosen: Bool,
                     action: @escaping () -> Void, preview: (() -> Void)? = nil) -> some View {
        HStack {
            Button(action: action) {
                HStack {
                    VStack(alignment: .leading) {
                        Text(title)
                        Text(detail).font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if isChosen { Image(systemName: "checkmark").foregroundStyle(.tint) }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if let preview {
                Button("Hear \(title)", systemImage: "play.circle", action: preview)
                    .labelStyle(.iconOnly)
                    .font(.title2)
                    .buttonStyle(.borderless)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    @ViewBuilder private var personalVoiceButton: some View {
        switch personalStatus {
        case .notDetermined:
            Button("Use my Personal Voice") {
                Task {
                    personalStatus = await AVSpeechSynthesizer.requestPersonalVoiceAuthorization()
                    Speaker.shared.refresh()
                    await load()
                }
            }
        case .denied:
            Text("Chef isn't allowed to use your Personal Voice. You can allow it in the iPhone's Settings › Chef.")
                .font(.footnote).foregroundStyle(.secondary)
        case .unsupported:
            Text("This iPhone doesn't support Personal Voice.")
                .font(.footnote).foregroundStyle(.secondary)
        default:
            if !voices.contains(where: { Speaker.rank($0) == 4 }) {
                Text("No Personal Voice yet. Make one in Settings › Accessibility › Personal Voice.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private func choose(_ id: String) {
        voiceID = id
        Speaker.shared.refresh()
    }

    private func load() async {
        voices = Speaker.englishVoices()
    }

    /// "en-GB" becomes "British English" style text, e.g. "English (United Kingdom)".
    static func accent(_ language: String) -> String {
        Locale.current.localizedString(forIdentifier: language) ?? language
    }
}
