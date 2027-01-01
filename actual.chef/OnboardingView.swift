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
    @AppStorage("voiceID") private var voiceID = ""     // a voice you picked yourself; empty = automatic
    @AppStorage("listenLanguage") private var listenLanguage = ""

    var body: some View {
        GenrePicker(genres: $genres, allowsLikeAll: allowsLikeAll)
        Section {
            if voiceID.isEmpty {
                Picker("Voice", selection: $voice) {
                    Text("Female").tag("female")
                    Text("Male").tag("male")
                }
                .pickerStyle(.segmented)
            }
            NavigationLink {
                VoicePickerView()
            } label: {
                LabeledContent("Choose a voice", value: voiceID.isEmpty ? "Automatic" : (Speaker.shared.voiceInfo(for: voice)?.name ?? "Automatic"))
            }
            Button("Hear it") { Speaker.shared.say("Hi chef. Shall we cook something nice tonight?", voice: voice) }
            Picker("Listens in", selection: $listenLanguage) {
                ForEach(ListenLanguage.choices, id: \.id) { Text($0.name).tag($0.id) }
            }
        } header: {
            Text("Sous chef")
        } footer: {
            if let info = Speaker.shared.voiceInfo(for: voice) {
                Text(info.canImprove
                     ? "The Sous chef speaks with \(info.name) and answers in the language you speak. For a much more human voice, download a Premium English voice (for example Zoe or Evan) in the iPhone's Settings › Accessibility › Spoken Content › Voices › English, or use your Personal Voice."
                     : "The Sous chef speaks with \(info.name) and answers in the language you speak.")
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

