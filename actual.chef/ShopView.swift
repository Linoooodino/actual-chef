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
        // Small title: a large title jumped under the pinned picker when the tab came back.
        .navigationBarTitleDisplayMode(.inline)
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
    /// The food waiting for "How much?".
    @State private var askingAmount: String?
    @State private var addedToList = 0
    @State private var scanItem: PhotosPickerItem?
    @State private var isShowingCamera = false
    @State private var isShowingLibrary = false
    @State private var isShowingDocumentCamera = false
    /// What the next photo is of: "Fridge", "Shelf", "Freezer" or `receipt`.
    @State private var scanKind = "Fridge"
    /// The photo to scan, from the camera or the library. Setting it starts a scan.
    @State private var scanPhoto: Data?
    /// Receipt pages from the document camera, held in memory only.
    @State private var receiptPages: [CGImage]?
    /// Shopping list items the last receipt seems to show, waiting for "Tick off?".
    @State private var tickOff: [ShoppingItem] = []
    private static let receipt = "Receipt"
    @State private var isScanning = false
    @State private var scanMessage: String?
    /// What the last scan found, waiting for you to check it.
    @State private var review: [ScanCandidate]?
    /// The photo or receipt pages of the scan being checked, so the Chef can point at what Chef missed.
    /// Only in memory; cleared as soon as the check screen closes.
    @State private var teachSource: TeachSource?
    @Query private var lessons: [ScanLesson]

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
                                    // Put it somewhere else at home, e.g. into the freezer.
                                    Section("Move to") {
                                        ForEach(pantryPlaces.filter { $0 != item.place }, id: \.self) { place in
                                            Button(PantryLogic.displayName(for: place), systemImage: PantryLogic.symbol(for: place)) {
                                                withAnimation(.snappy) { PantryLogic.move(item, to: place) }
                                            }
                                        }
                                    }
                                    if FoodArt.match(item.name) == nil {
                                        Button("Suggest a drawing", systemImage: Suggestions.symbol(for: Suggestions.missingDrawing)) {
                                            Suggestions.add(kind: Suggestions.missingDrawing, food: item.name, in: context)
                                        }
                                    }
                                    Button("Suggest: wrong date", systemImage: Suggestions.symbol(for: Suggestions.wrongDate)) {
                                        let date = item.bestBy.map { ($0.formatted(date: .abbreviated, time: .omitted)) } ?? "no date"
                                        Suggestions.add(kind: Suggestions.wrongDate,
                                                        text: "\(PantryLogic.displayName(for: item.place)), \(date)",
                                                        food: item.name, in: context)
                                    }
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
        .sheet(isPresented: Binding(get: { review != nil }, set: { if !$0 { review = nil; teachSource = nil } })) {
            ScanReviewView(rows: review ?? [], teach: teachSource) { rows in
                let added = ScanReview.add(rows, existing: items, in: context)
                scanMessage = added == 0 ? "Nothing new added." : "Added \(added) item\(added == 1 ? "" : "s")."
                if scanKind == Self.receipt {
                    tickOff = ReceiptReader.listItems(matching: rows.filter(\.include).map(\.name), in: shoppingItems)
                }
            }
        }
        .confirmationDialog(tickOffTitle, isPresented: Binding(get: { !tickOff.isEmpty },
                                                               set: { if !$0 { tickOff = [] } }),
                            titleVisibility: .visible) {
            Button("Tick off") {
                // Already added to "At home" above, so only the list is ticked.
                for item in tickOff { _ = ShoppingActions.buy(item, pantry: items, toPantry: false, in: context) }
                tickOff = []
            }
            Button("Not now", role: .cancel) { tickOff = [] }
        } message: {
            Text(tickOff.map(\.name).joined(separator: ", "))
        }
        .amountPrompt(for: $askingAmount, mode: .shop) { name, amount in add(name, amount: amount) }
        .sheet(item: $editing) { item in
            PantryEditView(item: item, onRunningLow: { runningLow(item) })
        }
        .task(id: scanItem) {
            // Library photo picked: load it, then hand it to the scan.
            guard let scanItem else { return }
            let data = try? await scanItem.loadTransferable(type: Data.self)
            self.scanItem = nil
            if scanKind == Self.receipt {
                // Receipts need full resolution for the small print.
                if let image = data.flatMap(ReceiptReader.uprightImage) { receiptPages = [image] }
                else { scanMessage = "Couldn't read that photo." }
            } else {
                scanPhoto = data
                if data == nil { scanMessage = "Couldn't read that photo." }
            }
        }
        .task(id: scanPhoto) { await scan() }
        .task(id: receiptPages?.count) { await readReceipt() }
        .photosPicker(isPresented: $isShowingLibrary, selection: $scanItem, matching: .images)
        .fullScreenCover(isPresented: $isShowingDocumentCamera) {
            DocumentCamera { pages in
                isShowingDocumentCamera = false
                if !pages.isEmpty { receiptPages = pages }
            }
            .ignoresSafeArea()
        }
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
                TextField("Add food, e.g. 2 milk", text: $newName, prompt: Text("Add food, e.g. 2 milk").foregroundStyle(Color.inkSecondary))
                    .onSubmit(addTyped)
                    .submitLabel(.done)
                Button("Add", systemImage: "plus.circle.fill", action: addTyped)
                    .labelStyle(.iconOnly)
                    .font(.title2)
                    .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if !newName.trimmingCharacters(in: .whitespaces).isEmpty {
                suggestionTiles
            }
            scanRow
            if let scanMessage {
                Text(scanMessage).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding()
        .glassEffect(in: .rect(cornerRadius: 20))
    }

    /// One Scan button: say what you're photographing, then take a photo or pick one.
    @ViewBuilder private var scanRow: some View {
        HStack {
            Menu {
                ForEach(pantryPlaces, id: \.self) { kind in
                    Menu(PantryLogic.displayName(for: kind)) { sourceButtons(for: kind) }
                        .disabled(ChefAI.unavailableReason != nil)
                }
                Menu("Receipt") { sourceButtons(for: Self.receipt) }
            } label: {
                Label("Scan", systemImage: "camera.viewfinder")
            }
            .buttonStyle(.glass)
            .disabled(isScanning)
            if isScanning { Spacer(); ProgressView() }
        }
        .font(.subheadline)
        if let reason = ChefAI.unavailableReason {
            AIUnavailableBanner(reason: reason + " You can still scan a receipt and pick the lines yourself.")
        }
    }

    @ViewBuilder private func sourceButtons(for kind: String) -> some View {
        if kind == Self.receipt, DocumentCamera.isAvailable {
            Button("Scan receipt", systemImage: "doc.viewfinder") { scanKind = kind; isShowingDocumentCamera = true }
        } else if kind != Self.receipt, CameraPicker.isAvailable {
            Button("Take photo", systemImage: "camera") { scanKind = kind; isShowingCamera = true }
        }
        Button("From library", systemImage: "photo.on.rectangle") { scanKind = kind; isShowingLibrary = true }
    }

    /// Food from the catalog that matches what you're typing, as tiles. Tap one to say how much.
    private var suggestionTiles: some View {
        let typed = GroceryInput.parse(newName.trimmingCharacters(in: .whitespaces))
        let matches = GroceryCatalog.search(typed.name, limit: 6)
        let exact = matches.contains { $0.name.caseInsensitiveCompare(typed.name) == .orderedSame }
        return LazyVGrid(columns: columns, spacing: 10) {
            if !exact && !typed.name.isEmpty {
                ShopTile(name: typed.name, amount: typed.amount, style: .add) { pick(typed.name, amount: typed.amount) }
            }
            ForEach(matches) { match in
                ShopTile(name: match.name, amount: typed.amount, style: .catalog) {
                    pick(match.name, amount: typed.amount)
                }
            }
        }
    }

    /// "2 milk" already says how much, so it's added straight away; otherwise Chef asks.
    private func pick(_ name: String, amount: String) {
        if amount.isEmpty { askingAmount = name } else { add(name, amount: amount) }
    }

    /// Return key: use the catalog's name when it matches exactly ("milk" → "Milk").
    private func addTyped() {
        let typed = GroceryInput.parse(newName.trimmingCharacters(in: .whitespaces))
        guard !typed.name.isEmpty else { return }
        let known = GroceryCatalog.search(typed.name).first { $0.name.caseInsensitiveCompare(typed.name) == .orderedSame }
        pick(known?.name ?? typed.name, amount: typed.amount)
    }

    /// Puts the food where it's usually kept and shows that place, so you see it arrive.
    private func add(_ name: String, amount: String) {
        let target = PantryLogic.place(forNew: name, chosen: place)
        withAnimation(.snappy) {
            context.insert(PantryLogic.makeItem(name: name, place: target, amount: amount))
            place = target
        }
        newName = ""
        let what = amount.isEmpty ? name : "\(amount) \(name)"
        scanMessage = "\(what) went in the \(PantryLogic.displayName(for: target).lowercased())."
        addedToList += 1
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
            // What the Chef taught for this place: the 40 newest, so scans stay just as quick after lots of teaching.
            let taught = lessons.filter { $0.kind == ScanLessons.photo && $0.place == scanKind }
                .sorted { $0.date > $1.date }
                .prefix(40)
            let known = taught.compactMap { lesson in lesson.featurePrint.map { ScanLessons.Known(name: lesson.name, print: $0) } }
            let usual = Array(Set(taught.map(\.name)))
            let found = try await ChefAI.foods(in: image, placeName: PantryLogic.displayName(for: scanKind), usual: usual)
            let spotted = await ScanLessons.matches(in: image, known: known)
            var rows = ScanReview.candidates(from: (found + spotted).map { ($0, scanKind) }, existing: items)
            let foundKeys = Set(found.map { ScanReview.clean($0).lowercased() })
            for index in rows.indices where !foundKeys.contains(rows[index].name.lowercased()) { rows[index].taught = true }
            teachSource = .photo(image, place: scanKind)
            // Even when Chef found nothing, open the check screen so the Chef can show what it missed.
            if rows.isEmpty { scanMessage = "Chef didn't find any food in that photo. Show it what's there." }
            review = rows
        } catch {
            print("ChefAI.foods failed:", error)
            scanMessage = "Chef couldn't read that photo. Try another one, or add food by hand."
        }
    }

    /// Reads the receipt pages, then shows the food for checking. Nothing from the receipt is
    /// saved or logged: only the food names you confirm end up in "At home".
    private func readReceipt() async {
        guard let pages = receiptPages, !pages.isEmpty else { return }
        isScanning = true
        scanMessage = nil
        defer { isScanning = false; receiptPages = nil }
        let codes = Dictionary(lessons.filter { $0.kind == ScanLessons.receipt && !$0.lineCode.isEmpty }
            .map { ($0.lineCode, $0.name) }, uniquingKeysWith: { first, _ in first })
        guard let (names, usedAI, taughtNames) = try? await ReceiptReader.foods(in: pages, taught: codes) else {
            scanMessage = "Chef couldn't read that receipt. Try again in good light, flat on a table."
            return
        }
        var rows = ScanReview.candidates(from: names.map { ($0, ReceiptReader.place(for: $0)) }, existing: items,
                                         switchedOn: usedAI)
        // Lines the Chef taught earlier: switched on and marked, even without Apple Intelligence.
        for name in taughtNames {
            let clean = ScanReview.clean(name)
            if let index = rows.firstIndex(where: { $0.name.caseInsensitiveCompare(clean) == .orderedSame }) {
                rows[index].include = !rows[index].alreadyHave
            } else if let row = ScanReview.candidates(from: [(clean, ReceiptReader.place(for: clean))], existing: items).first {
                var taught = row
                taught.taught = true
                rows.insert(taught, at: 0)
            }
        }
        teachSource = .receipt(pages)
        if rows.isEmpty {
            scanMessage = "Chef didn't find any food on that receipt. Show it which lines are food."
        } else if !usedAI {
            scanMessage = "Switch on the lines that are food, and give them a short name."
        }
        review = rows
    }

    private var tickOffTitle: String {
        "Tick off \(tickOff.count) item\(tickOff.count == 1 ? "" : "s") on your shopping list?"
    }
}

/// One food you have: emoji, name and use-by date ("~" when it's Chef's guess).
struct PantryTile: View {
    @AppStorage("units") private var units = UnitSystem.localDefault.rawValue
    let item: PantryItem
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                FoodIcon(name: item.name, size: 52, fallback: item.icon)
                Text(item.name)
                    .font(.footnote.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                if !item.amount.isEmpty {
                    Text(AmountText.display(item.amount, in: UnitSystem(rawValue: units) ?? .metric))
                        .font(.caption.weight(.bold).monospacedDigit())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(.fill.secondary, in: .capsule)
                }
                if let bestBy = item.bestBy {
                    let soon = PantryLogic.isSoon(bestBy)
                    Label(PantryLogic.dateText(bestBy, guess: item.bestByIsGuess),
                          systemImage: soon ? "exclamationmark.circle.fill" : "calendar")
                        .labelStyle(.titleAndIcon)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(soon ? Color.paintWarn : Color.inkSecondary)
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
                Group {
                    Section {
                        TextField("Name", text: $item.name, prompt: Text("Name").foregroundStyle(Color.inkSecondary))
                        TextField("How much, e.g. 2× or 500 g", text: $item.amount, prompt: Text("How much, e.g. 2× or 500 g").foregroundStyle(Color.inkSecondary))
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
                .listRowBackground(Color.paintCard)
            }
            .paintedList(.shop)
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
    let container = try! ModelContainer(for: Meal.self, ProjectMessage.self, PantryItem.self, ShoppingItem.self, ProjectPlan.self,
                                        configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    SampleData.insert(into: container.mainContext)
    return NavigationStack { ShopView() }
        .modelContainer(container)
}

#Preview("At home") {
    let container = try! ModelContainer(for: Meal.self, ProjectMessage.self, PantryItem.self, ShoppingItem.self, ProjectPlan.self,
                                        configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    SampleData.insert(into: container.mainContext)
    return NavigationStack { PantryList() }
        .modelContainer(container)
}
