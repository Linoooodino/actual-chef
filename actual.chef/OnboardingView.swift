//
//  OnboardingView.swift
//  MyApp
//
//  Created by Lino Kaethner on 27.12.26.
//


import SwiftUI
import SwiftData
import AVFoundation

let allGadgets = ["Oven", "Hob", "Microwave", "Air fryer", "Blender", "Hand blender", "Food processor",
                  "Stand mixer", "Pan", "Cast-iron pan", "Wok", "Pot", "Pressure cooker", "Rice cooker",
                  "Toaster", "Grill", "Kitchen scale", "Thermometer", "Mortar", "Steamer"]
let cookingLevels = ["Beginner", "Home cook", "Expert"]
let coachingStyles = ["Quiet", "Hints", "Coach", "Teacher"]

struct OnboardingView: View {
    @Environment(\.modelContext) private var context
    @AppStorage("onboarded") private var onboarded = false
    @AppStorage("chefName") private var name = ""
    @AppStorage("kitchenName") private var kitchenName = "Kitchen 1"
    @AppStorage("level") private var level = "Home cook"
    @AppStorage("coaching") private var coaching = "Hints"
    @State private var step = 1
    @State private var picked: Set<String> = []

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    switch step {
                    case 1:
                        Section {
                            TextField("Your name", text: $name, prompt: Text("Your name").foregroundStyle(Color.inkSecondary))
                                .textContentType(.givenName)
                                .submitLabel(.next)
                                .onSubmit { if canContinue { step += 1 } }
                        } header: {
                            Text("Hi! What should I call you?")
                        } footer: {
                            Text("Chef needs a name to greet you.")
                        }
                    case 2:
                        Section("Your kitchen") {
                            TextField("Kitchen name", text: $kitchenName, prompt: Text("Kitchen name").foregroundStyle(Color.inkSecondary))
                            Picker("Cooking level", selection: $level) {
                                ForEach(cookingLevels, id: \.self) { Text($0) }
                            }
                            Picker("Coaching", selection: $coaching) {
                                ForEach(coachingStyles, id: \.self) { Text($0) }
                            }
                        }
                    case 3:
                        Section("What is in your kitchen?") {
                            ForEach(allGadgets, id: \.self) { gadget in
                                CheckRow(title: gadget, isOn: picked.contains(gadget)) {
                                    picked.formSymmetricDifference([gadget])
                                }
                            }
                        }
                    default:
                        MusicVoiceSections(allowsLikeAll: true)
                    }
                }
                .listRowBackground(Color.paintCard)
            }
            .paintedList(.cook)
            .navigationTitle("Step \(step) of 4")
            .safeAreaBar(edge: .bottom) {
                HStack {
                    if step > 1 {
                        Button("Back", systemImage: "chevron.left") { step -= 1 }
                            .buttonStyle(.glass)
                    }
                    Spacer()
                    Button(step < 4 ? "Next" : "Start cooking") {
                        if step < 4 { step += 1 } else { finish() }
                    }
                    .buttonStyle(.glassProminent)
                    .foregroundStyle(Mode.cook.onAccent)
                    .disabled(!canContinue)
                }
                .controlSize(.large)
                .padding()
            }
            .animation(.default, value: step)
        }
    }

    /// Step 1 needs a name; the other steps can be skipped.
    private var canContinue: Bool {
        step != 1 || !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func finish() {
        name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        for gadget in picked { context.insert(Gadget(name: gadget)) }
        onboarded = true
    }
}

struct CheckRow: View {
    let title: String
    let isOn: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack {
                Text(title).foregroundStyle(Color.primary)
                Spacer()
                if isOn { Image(systemName: "checkmark") }
            }
        }
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Used in onboarding and in Settings.
struct MusicVoiceSections: View {
    /// In onboarding each genre gets "Like all".
    var allowsLikeAll = false
    @AppStorage("genres") private var genres = ""
    @AppStorage("voice") private var voice = "female"   // "female" or "male"

    var body: some View {
        GenrePicker(genres: $genres, allowsLikeAll: allowsLikeAll)
        Section {
            Picker("Voice", selection: $voice) {
                Text("Female").tag("female")
                Text("Male").tag("male")
            }
            .pickerStyle(.segmented)
            Button("Hear it") { Speaker.shared.say("Hi chef, shall we cook?", voice: voice) }
        } header: {
            Text("Chef's voice")
        } footer: {
            if let info = Speaker.shared.voiceInfo(for: voice) {
                Text(info.canImprove
                     ? "Chef speaks with \(info.name). For a more natural voice, download an Enhanced or Premium English voice in the iPhone's Settings › Accessibility › Spoken Content › Voices."
                     : "Chef speaks with \(info.name).")
            }
        }
    }
}

/// Plays 3 real songs in the Music app to check that playing works on this iPhone.
struct MusicPlayTest: View {
    @State private var result: String?
    @State private var isWorking = false

    var body: some View {
        Section {
            Button {
                Task { await run() }
            } label: {
                HStack {
                    Label("Play 3 songs in Music", systemImage: "play.circle")
                    if isWorking { Spacer(); ProgressView() }
                }
            }
            .disabled(isWorking)
            if let result { Text(result).font(.footnote).foregroundStyle(.secondary) }
        } header: {
            Text("Apple Music test")
        } footer: {
            Text("Finds 3 songs with Apple's music search and plays them in the Music app. Only the artist name is sent.")
        }
    }

    private func run() async {
        isWorking = true
        defer { isWorking = false }
        do {
            let songs = try await ITunesSearch.songs(by: "Norah Jones").filter { !$0.explicit }.prefix(3)
            guard !songs.isEmpty else { result = "No songs found."; return }
            if let problem = await AppleMusicPlayer.play(Array(songs)) {
                result = problem
            } else {
                result = "Playing: " + songs.map(\.title).joined(separator: ", ")
            }
        } catch {
            result = "Couldn't reach Apple's music search. Check your internet."
        }
    }
}

@MainActor final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = Speaker()
    private let synthesizer = AVSpeechSynthesizer()

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    /// True while Chef is talking, so hands-free mode doesn't hear its own voice as a command.
    var isSpeaking: Bool { synthesizer.isSpeaking }

    /// Stops talking straight away, e.g. when you start speaking to Chef.
    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
    }

    /// The voice Chef uses for that gender, and whether a nicer one could be downloaded.
    func voiceInfo(for voice: String) -> (name: String, canImprove: Bool)? {
        guard let chosen = Self.bestVoice(male: voice == "male") else { return nil }
        let quality = switch chosen.quality {
        case .premium: " (Premium)"
        case .enhanced: " (Enhanced)"
        default: ""
        }
        return (chosen.name + quality, chosen.quality == .default)
    }

    /// Looking up voices is slow, so remember the result per gender.
    private var voiceCache: [String: AVSpeechSynthesisVoice?] = [:]

    func say(_ text: String, voice: String) {
        // Don't talk inside Xcode previews.
        guard ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1" else { return }
        let utterance = AVSpeechUtterance(string: text)
        if !voice.isEmpty {
            if voiceCache[voice] == nil { voiceCache[voice] = Self.bestVoice(male: voice == "male") }
            utterance.voice = voiceCache[voice] ?? nil
        }
        startAudio()
        synthesizer.stopSpeaking(at: .immediate)
        synthesizer.speak(utterance)
    }

    /// The best-sounding English voice of that gender on this iPhone, in your English (UK, US…) if there is one.
    private static func bestVoice(male: Bool) -> AVSpeechSynthesisVoice? {
        let gender: AVSpeechSynthesisVoiceGender = male ? .male : .female
        let english = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("en") && $0.gender == gender }
        let local = english.filter { $0.language == AVSpeechSynthesisVoice.currentLanguageCode() }
        return (local.isEmpty ? english : local).max { $0.quality.rawValue < $1.quality.rawValue }
    }

    /// Without this, iOS treats Chef's voice like a game sound and mutes it when the phone is on silent.
    /// Your music gets quieter while Chef talks, then comes back.
    private func startAudio() {
        let session = AVAudioSession.sharedInstance()
        // While hands-free is listening, the microphone setup already plays sound: leave it alone.
        guard session.category != .playAndRecord else { return }
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.stopAudio() }
    }

    private func stopAudio() {
        let session = AVAudioSession.sharedInstance()
        guard !synthesizer.isSpeaking, session.category == .playback else { return }
        try? session.setActive(false, options: .notifyOthersOnDeactivation)   // your music gets loud again
    }
}
