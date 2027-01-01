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
    @AppStorage("level") private var level = "Home cook"
    @AppStorage("coaching") private var coaching = "Hints"
    @State private var addedSamples = false

    private var notOwned: [String] {
        allGadgets.filter { item in !gadgets.contains { $0.name == item } }
    }

    var body: some View {
        Form {
            Group {
                Section {
                    NavigationLink {
                        MoreSettingsView()
                    } label: {
                        Label("More settings", systemImage: "slider.horizontal.3")
                    }
                } footer: {
                    Text("Colour theme, Light or Dark, and the brushed glaze.")
                }
                Section("Chef") {
                    TextField("Your name", text: $name, prompt: Text("Your name").foregroundStyle(Color.inkSecondary))
                    Picker("Cooking level", selection: $level) {
                        ForEach(cookingLevels, id: \.self) { Text($0) }
                    }
                }
                Section("In your kitchen (swipe to remove)") {
                    ForEach(gadgets) { Text($0.name) }
                        .onDelete { offsets in
                            for index in offsets { context.delete(gadgets[index]) }
                        }
                    Menu("Add gadget") {
                        ForEach(notOwned, id: \.self) { item in
                            Button(item) { context.insert(Gadget(name: item)) }
                        }
                    }
                }
                Section("Kitchen") {
                    TextField("Kitchen name", text: $kitchenName, prompt: Text("Kitchen name").foregroundStyle(Color.inkSecondary))
                    Picker("Coaching", selection: $coaching) {
                        ForEach(coachingStyles, id: \.self) { Text($0) }
                    }
                }
                MusicVoiceSections()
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
            }
            .listRowBackground(Color.paintCard)
        }
        .paintedList(.cook)
        .tint(Mode.cook.color)
        .navigationTitle("Settings")
    }
}

#Preview("Settings") {
    NavigationStack { SettingsView() }
        .modelContainer(for: [Gadget.self, Meal.self, ProjectMessage.self, PantryItem.self, ShoppingItem.self,
                              ProjectPlan.self, FriendRating.self], inMemory: true)
}