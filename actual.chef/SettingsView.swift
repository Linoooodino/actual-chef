//
//  SettingsView.swift
//  MyApp
//
//  Created by Lino Kaethner on 27.12.26.
//


import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Gadget.name) private var gadgets: [Gadget]
    @AppStorage("chefName") private var name = ""
    @AppStorage("kitchenName") private var kitchenName = "Kitchen 1"
    @AppStorage("units") private var units = UnitSystem.localDefault.rawValue
    @AppStorage("level") private var level = "Home cook"
    @AppStorage("coaching") private var coaching = "Hints"
    @State private var addedSamples = false
    @Query private var suggestions: [Suggestion]
    private var suggestionCount: Int { suggestions.count }
    @Query private var lessons: [ScanLesson]
    private var lessonCount: Int { lessons.count }

    var body: some View {
        Form {
            Group {
                Section("Chef") {
                    TextField("Your name", text: $name, prompt: Text("Your name").foregroundStyle(Color.inkSecondary))
                    Picker("Cooking level", selection: $level) {
                        ForEach(cookingLevels, id: \.self) { Text($0) }
                    }
                }
                Section("Kitchen") {
                    TextField("Kitchen name", text: $kitchenName, prompt: Text("Kitchen name").foregroundStyle(Color.inkSecondary))
                    Picker("Units", selection: $units) {
                        ForEach(UnitSystem.allCases) { system in
                            Text("\(system.title) (\(system.examples))").tag(system.rawValue)
                        }
                    }
                    Picker("Coaching", selection: $coaching) {
                        ForEach(coachingStyles, id: \.self) { Text($0) }
                    }
                    NavigationLink {
                        GadgetsView()
                    } label: {
                        LabeledContent {
                            Text("\(gadgets.count)")
                        } label: {
                            Label("Cooking gadgets", systemImage: "frying.pan")
                        }
                    }
                }
                MusicVoiceSections()
                Section {
                    NavigationLink {
                        SuggestionsView()
                    } label: {
                        LabeledContent {
                            if suggestionCount > 0 { Text("\(suggestionCount)") }
                        } label: {
                            Label("Suggestions", systemImage: "lightbulb")
                        }
                    }
                    NavigationLink {
                        LearnedView()
                    } label: {
                        LabeledContent {
                            if lessonCount > 0 { Text("\(lessonCount)") }
                        } label: {
                            Label("What Chef has learned", systemImage: "graduationcap")
                        }
                    }
                } header: {
                    Text("Help Chef get better")
                } footer: {
                    Text("Note missing drawings, wrong dates or scans that went wrong, and see what Chef learned from your scans. Everything stays on your iPhone.")
                }
                Section {
                    Button("Add sample meals and groceries", systemImage: "wand.and.stars") {
                        SampleData.insert(into: context)
                        addedSamples = true
                    }
                    .disabled(addedSamples)
                } header: {
                    Text("Demo")
                } footer: {
                    Text("Fills the Journal and Shop tabs so you can show the app.")
                }
                Section {
                    NavigationLink {
                        MoreSettingsView()
                    } label: {
                        Label("More settings", systemImage: "slider.horizontal.3")
                    }
                } footer: {
                    Text("Colour theme, Light or Dark, glaze, kintsugi and the Apple Music test.")
                }
            }
            .listRowBackground(Color.paintCard)
        }
        .paintedList(.cook)
        .tint(Mode.cook.color)
        .navigationTitle("Settings")
    }
}

/// The gadgets in your kitchen, on their own screen so Settings stays short.
struct GadgetsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Gadget.name) private var gadgets: [Gadget]

    private var notOwned: [String] {
        allGadgets.filter { item in !gadgets.contains { $0.name == item } }
    }

    var body: some View {
        Form {
            Group {
                Section {
                    if gadgets.isEmpty { Text("No gadgets yet.").foregroundStyle(Color.inkSecondary) }
                    ForEach(gadgets) { Text($0.name) }
                        .onDelete { offsets in
                            for index in offsets { context.delete(gadgets[index]) }
                        }
                } header: {
                    Text("In your kitchen")
                } footer: {
                    Text("Swipe left to remove one. Chef plans recipes with what you have.")
                }
                if !notOwned.isEmpty {
                    Section("Add") {
                        ForEach(notOwned, id: \.self) { item in
                            Button(item, systemImage: "plus.circle") { context.insert(Gadget(name: item)) }
                        }
                    }
                }
            }
            .listRowBackground(Color.paintCard)
        }
        .paintedList(.cook)
        .tint(Mode.cook.color)
        .navigationTitle("Cooking gadgets")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview("Settings") {
    NavigationStack { SettingsView() }
        .modelContainer(for: [Gadget.self, Meal.self, ProjectMessage.self, PantryItem.self, ShoppingItem.self,
                              ProjectPlan.self, FriendRating.self], inMemory: true)
}