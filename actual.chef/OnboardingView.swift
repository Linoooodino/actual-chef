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
                    Section("Hi! What should I call you?") { TextField("Your name", text: $name) }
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
            .safeAreaInset(edge: .bottom) {
                Button(step < 4 ? "Next" : "Start cooking") {
                    if step < 4 { step += 1 } else { finish() }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding()
            }
        }
    }

    private func finish() {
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
    }
}

/// Used in onboarding and in Settings.
struct MusicVoiceSections: View {
    @AppStorage("genres") private var genres = ""
    @AppStorage("voice") private var voice = ""   // "female" or "male"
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

    func say(_ text: String, voice: String) {
        let utterance = AVSpeechUtterance(string: text)
        if !voice.isEmpty {
            let gender: AVSpeechSynthesisVoiceGender = voice == "male" ? .male : .female
            utterance.voice = AVSpeechSynthesisVoice.speechVoices()
                .first { $0.language.hasPrefix("en") && $0.gender == gender }
        }
        synthesizer.stopSpeaking(at: .immediate)
        synthesizer.speak(utterance)
    }
}