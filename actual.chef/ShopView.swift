//
//  ShopView.swift
//  MyApp
//

import SwiftUI
import SwiftData
import PhotosUI

let pantryPlaces = PantryLogic.places

/// Shop tab: what you have (pantry) and what you need (shopping list).
struct ShopView: View {
    enum Page: String, CaseIterable { case pantry = "Pantry", list = "Shopping list" }
    @State private var page = Page.list

    var body: some View {
        Group {
            switch page {
            case .pantry: PantryList()
            case .list: ShoppingList()
            }
        }
        .navigationTitle("Shop")
        .safeAreaBar(edge: .top) {
            Picker("Page", selection: $page) {
                ForEach(Page.allCases, id: \.self) { Text($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
    }
}

struct PantryList: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \PantryItem.name) private var items: [PantryItem]
    @State private var newName = ""
    @State private var newPlace = "Fridge"
    @State private var scanItem: PhotosPickerItem?
    @State private var isShowingCamera = false
    /// The photo to scan, from the camera or the library. Setting it starts a scan.
    @State private var scanPhoto: Data?
    @State private var isScanning = false
    @State private var scanMessage: String?

    var body: some View {
        List {
            Section {
                HStack {
                    TextField("Add food", text: $newName)
                        .onSubmit(add)
                    Picker("Place", selection: $newPlace) {
                        ForEach(pantryPlaces, id: \.self) { Text($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                    Button("Add", systemImage: "plus.circle.fill", action: add)
                        .labelStyle(.iconOnly)
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                scanRow
            } footer: {
                if let scanMessage { Text(scanMessage) }
            }

            ForEach(pantryPlaces, id: \.self) { place in
                let inPlace = items.filter { $0.place == place }
                if !inPlace.isEmpty {
                    Section(place) {
                        ForEach(inPlace) { item in
                            PantryRow(item: item)
                                .swipeActions(edge: .leading) {
                                    Button("Running low", systemImage: "cart.badge.plus") {
                                        context.insert(ShoppingItem(name: item.name))
                                    }
                                    .tint(.green)
                                }
                                .swipeActions(edge: .trailing) {
                                    Button("Delete", systemImage: "trash", role: .destructive) {
                                        context.delete(item)
                                    }
                                }
                        }
                    }
                }
            }
        }
        .task(id: scanItem) {
            // Library photo picked: load it, then hand it to the scan.
            guard let scanItem else { return }
            scanPhoto = try? await scanItem.loadTransferable(type: Data.self)
            if scanPhoto == nil { scanMessage = "Couldn't read that photo." }
            self.scanItem = nil
        }
        .task(id: scanPhoto) { await scan() }
        .fullScreenCover(isPresented: $isShowingCamera) {
            CameraPicker { data in
                isShowingCamera = false
                scanPhoto = data
            }
            .ignoresSafeArea()
        }
    }

    @ViewBuilder private var scanRow: some View {
        if let reason = ChefAI.unavailableReason {
            AIUnavailableBanner(reason: reason)
        } else {
            if CameraPicker.isAvailable {
                Button {
                    isShowingCamera = true
                } label: {
                    HStack {
                        Label("Take a photo of your fridge", systemImage: "camera")
                        if isScanning { Spacer(); ProgressView() }
                    }
                }
                .disabled(isScanning)
            }
            PhotosPicker(selection: $scanItem, matching: .images) {
                HStack {
                    Label("Scan a photo from your library", systemImage: "photo.on.rectangle")
                    if isScanning && !CameraPicker.isAvailable { Spacer(); ProgressView() }
                }
            }
            .disabled(isScanning)
        }
    }

    private func add() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        context.insert(PantryItem(name: name, icon: PantryLogic.icon(for: newPlace), place: newPlace))
        newName = ""
    }

    /// Ask the on-device model what food is in the photo and add anything new.
    private func scan() async {
        guard let scanPhoto else { return }
        isScanning = true
        scanMessage = nil
        defer { isScanning = false; self.scanPhoto = nil }
        do {
            guard let image = PhotoTools.cgImage(from: scanPhoto) else {
                scanMessage = "Couldn't read that photo."
                return
            }
            let found = try await ChefAI.foods(in: image)
            let new = PantryLogic.newFoods(found, existing: items.map(\.name))
            for food in new {
                let place = PantryLogic.place(matching: food.place)
                context.insert(PantryItem(name: food.name.capitalized, icon: PantryLogic.icon(for: place), place: place))
            }
            scanMessage = new.isEmpty ? "No new food found." : "Added \(new.count) item\(new.count == 1 ? "" : "s")."
        } catch {
            print("ChefAI.foods failed:", error)
            scanMessage = "Chef couldn't read that photo. Try another one, or add food by hand."
        }
    }
}

struct PantryRow: View {
    let item: PantryItem

    private func isSoon(_ date: Date) -> Bool { date < .now.addingTimeInterval(2 * 24 * 60 * 60) }

    var body: some View {
        HStack {
            Text(item.icon).accessibilityHidden(true)
            Text(item.name)
            Spacer()
            if let bestBy = item.bestBy {
                Text(bestBy, format: .dateTime.day().month())
                    .font(.caption)
                    .foregroundStyle(isSoon(bestBy) ? Color.red : Color.secondary)
                    .accessibilityLabel(Text("best by \(bestBy.formatted(.dateTime.day().month()))"))
                if isSoon(bestBy) {
                    // Not only colour: an icon also marks food that needs eating soon.
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                        .accessibilityLabel("Use soon")
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    let container = try! ModelContainer(for: Meal.self, PantryItem.self, ShoppingItem.self, ProjectPlan.self,
                                        configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    SampleData.insert(into: container.mainContext)
    return NavigationStack { ShopView() }
        .modelContainer(container)
}
