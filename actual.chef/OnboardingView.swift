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
let allGenres = ["Pop", "Indie", "Hip-hop", "Jazz", "Soul", "Latin", "Electronic", "Classical", "Rock", "Afrobeats"]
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
                switch step {
                case 1:
                    Section {
                        TextField("Your name", text: $name)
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
                        TextField("Kitchen name", text: $kitchenName)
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
                    MusicVoiceSections()
                }
            }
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
    @AppStorage("genres") private var genres = ""
    @AppStorage("voice") private var voice = "female"   // "female" or "male"
    private var picked: Set<String> { Set(genres.split(separator: ",").map(String.init)) }

    var body: some View {
        Section("Music you cook to") {
            ForEach(allGenres, id: \.self) { genre in
                CheckRow(title: genre, isOn: picked.contains(genre)) {
                    genres = picked.symmetricDifference([genre]).sorted().joined(separator: ",")
                }
            }
        }
        Section("Chef's voice") {
            Picker("Voice", selection: $voice) {
                Text("Female").tag("female")
                Text("Male").tag("male")
            }
            .pickerStyle(.segmented)
            Button("Hear it") { Speaker.shared.say("Hi chef, shall we cook?", voice: voice) }
        }
    }
}

@MainActor final class Speaker {
    static let shared = Speaker()
    private let synthesizer = AVSpeechSynthesizer()

    /// True while Chef is talking, so hands-free mode doesn't hear its own voice as a command.
    var isSpeaking: Bool { synthesizer.isSpeaking }

    /// Looking up voices is slow, so remember the result per gender.
    private var voiceCache: [String: AVSpeechSynthesisVoice?] = [:]

    func say(_ text: String, voice: String) {
        // Don't talk inside Xcode previews.
        guard ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1" else { return }
        let utterance = AVSpeechUtterance(string: text)
        if !voice.isEmpty {
            if voiceCache[voice] == nil {
                let gender: AVSpeechSynthesisVoiceGender = voice == "male" ? .male : .female
                voiceCache[voice] = AVSpeechSynthesisVoice.speechVoices()
                    .first { $0.language.hasPrefix("en") && $0.gender == gender }
            }
            utterance.voice = voiceCache[voice] ?? nil
        }
        synthesizer.stopSpeaking(at: .immediate)
        synthesizer.speak(utterance)
    }
}