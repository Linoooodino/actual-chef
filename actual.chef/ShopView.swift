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
    enum Page: String, CaseIterable { case pantry = "At home", list = "Shopping list" }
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
/// What you have at home: Fridge, Pantry and Freezer as emoji tiles.
struct PantryList: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \PantryItem.name) private var items: [PantryItem]
    @Query private var shoppingItems: [ShoppingItem]
    @AppStorage("pantryPlace") private var place = "Fridge"
    @AppStorage("pantrySort") private var sort = PantryLogic.Sort.useFirst
    @State private var newName = ""
    @State private var editing: PantryItem?
    @State private var addedToList = 0
    @State private var scanItem: PhotosPickerItem?
    @State private var isShowingCamera = false
    /// The photo to scan, from the camera or the library. Setting it starts a scan.
    @State private var scanPhoto: Data?
    @State private var isScanning = false
    @State private var scanMessage: String?
    /// What the last scan found, waiting for you to check it.
    @State private var review: [ScanCandidate]?

    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 10)]
    private var inPlace: [PantryItem] { PantryLogic.sorted(items.filter { $0.place == place }, by: sort) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Picker("Place", selection: $place) {
                    ForEach(pantryPlaces, id: \.self) { Text(PantryLogic.displayName(for: $0)) }
                }
                .pickerStyle(.segmented)

                addCard

                HStack {
                    Text("\(inPlace.count) in the \(PantryLogic.displayName(for: place).lowercased())")
                        .font(.headline)
                    Spacer()
                    Picker("Sort", selection: $sort) {
                        ForEach(PantryLogic.Sort.allCases, id: \.self) { Text($0.rawValue) }
                    }
                    .pickerStyle(.menu)
                }

                if inPlace.isEmpty {
                    Text("Nothing here yet. Add food above, or tick things off your shopping list.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                } else {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(inPlace) { item in
                            PantryTile(item: item) { editing = item }
                                .contextMenu {
                                    Button("Running low", systemImage: "cart.badge.plus") { runningLow(item) }
                                    Button("Delete", systemImage: "trash", role: .destructive) { context.delete(item) }
                                }
                        }
                    }
                }

                Text("~ dates are Chef's cautious guess. Always check the pack, and look and smell before eating.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding()
        }
        .sensoryFeedback(.impact(weight: .light), trigger: addedToList)
        .sheet(isPresented: Binding(get: { review != nil }, set: { if !$0 { review = nil } })) {
            ScanReviewView(rows: review ?? []) { rows in
                let added = ScanReview.add(rows, existing: items, in: context)
                scanMessage = added == 0 ? "Nothing new added." : "Added \(added) item\(added == 1 ? "" : "s")."
            }
        }
        .sheet(item: $editing) { item in
            PantryEditView(item: item, onRunningLow: { runningLow(item) })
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

    private var addCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                TextField("Add to \(PantryLogic.displayName(for: place).lowercased())", text: $newName)
                    .onSubmit(add)
                    .submitLabel(.done)
                Button("Add", systemImage: "plus.circle.fill", action: add)
                    .labelStyle(.iconOnly)
                    .font(.title2)
                    .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            scanRow
            if let scanMessage {
                Text(scanMessage).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding()
        .glassEffect(in: .rect(cornerRadius: 20))
    }

    @ViewBuilder private var scanRow: some View {
        if let reason = ChefAI.unavailableReason {
            AIUnavailableBanner(reason: reason)
        } else {
            HStack {
                if CameraPicker.isAvailable {
                    Button("Photo", systemImage: "camera") { isShowingCamera = true }
                }
                PhotosPicker(selection: $scanItem, matching: .images) {
                    Label("From library", systemImage: "photo.on.rectangle")
                }
                if isScanning { Spacer(); ProgressView() }
            }
            .buttonStyle(.glass)
            .font(.subheadline)
            .disabled(isScanning)
        }
    }

    private func add() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        context.insert(PantryLogic.makeItem(name: name, place: place))
        newName = ""
    }

    /// Puts it on the shopping list, or brings back the bought one, never twice.
    private func runningLow(_ item: PantryItem) {
        ShoppingActions.add(item.name, amount: "", existing: shoppingItems, in: context)
        addedToList += 1
        scanMessage = "\(item.name) is on your shopping list."
    }

    /// Ask the on-device model what food is in the photo, then let you check it before anything is added.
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
            let rows = ScanReview.candidates(from: found.map { ($0.name, $0.place) }, existing: items)
            if rows.isEmpty { scanMessage = "Chef didn't find any food in that photo." } else { review = rows }
        } catch {
            print("ChefAI.foods failed:", error)
            scanMessage = "Chef couldn't read that photo. Try another one, or add food by hand."
        }
    }
}

/// One food you have: emoji, name and use-by date ("~" when it's Chef's guess).
struct PantryTile: View {
    let item: PantryItem
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Text(item.icon).font(.system(size: 34)).accessibilityHidden(true)
                Text(item.name)
                    .font(.footnote.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                if let bestBy = item.bestBy {
                    let soon = PantryLogic.isSoon(bestBy)
                    Label(PantryLogic.dateText(bestBy, guess: item.bestByIsGuess),
                          systemImage: soon ? "exclamationmark.circle.fill" : "calendar")
                        .labelStyle(.titleAndIcon)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(soon ? Color.red : Color.secondary)
                }
            }
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, minHeight: 104)
            .padding(6)
            .background(.fill.tertiary, in: .rect(cornerRadius: 18))
            .contentShape(.rect(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(PantryLogic.accessibilityText(item))
        .accessibilityHint("Edit")
    }
}

/// Change name, place and use-by date, or delete.
struct PantryEditView: View {
    @Bindable var item: PantryItem
    var onRunningLow: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    private var hasDate: Binding<Bool> {
        Binding(get: { item.bestBy != nil }, set: { on in
            if on {
                item.bestBy = PantryLogic.estimatedUseBy(for: item.name, place: item.place)
                    ?? Calendar.current.date(byAdding: .day, value: 3, to: .now)
                item.bestByIsGuess = PantryLogic.estimatedUseBy(for: item.name, place: item.place) != nil
            } else {
                item.bestBy = nil
                item.bestByIsGuess = false
            }
        })
    }

    private var date: Binding<Date> {
        Binding(get: { item.bestBy ?? .now }, set: {
            item.bestBy = $0
            item.bestByIsGuess = false          // you set it, so it's no longer a guess
        })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $item.name)
                    Picker("Place", selection: $item.place) {
                        ForEach(pantryPlaces, id: \.self) { Text(PantryLogic.displayName(for: $0)) }
                    }
                }
                Section {
                    Toggle("Use-by date", isOn: hasDate)
                    if item.bestBy != nil {
                        DatePicker("Use by", selection: date, displayedComponents: .date)
                    }
                } footer: {
                    if item.bestByIsGuess {
                        Text("~ This date is Chef's cautious guess for this kind of food. It's not a safety check: use the date on the pack, and look and smell before eating.")
                    }
                }
                Section {
                    Button("Running low: add to shopping list", systemImage: "cart.badge.plus") {
                        onRunningLow()
                        dismiss()
                    }
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        context.delete(item)
                        dismiss()
                    }
                }
            }
            .navigationTitle(item.name.isEmpty ? "Food" : item.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}


#Preview {
    let container = try! ModelContainer(for: Meal.self, PantryItem.self, ShoppingItem.self, ProjectPlan.self,
                                        configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    SampleData.insert(into: container.mainContext)
    return NavigationStack { ShopView() }
        .modelContainer(container)
}

#Preview("At home") {
    let container = try! ModelContainer(for: Meal.self, PantryItem.self, ShoppingItem.self, ProjectPlan.self,
                                        configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    SampleData.insert(into: container.mainContext)
    return NavigationStack { PantryList() }
        .modelContainer(container)
}
