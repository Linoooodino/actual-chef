//
//  ShoppingListView.swift
//  MyApp
//
//  Shopping list as big tappable tiles, grouped in store order.
//  Tap a tile when it's in your basket; tap a recent one to need it again.
//

import SwiftUI
import SwiftData

extension Color {
    /// Dark enough green that white text on it passes contrast checks in light and dark mode.
    static let shopTile = Color(red: 0.08, green: 0.42, blue: 0.30)
}

struct ShoppingList: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \ShoppingItem.name) private var allItems: [ShoppingItem]
    @Query private var pantry: [PantryItem]
    @Query(sort: \ProjectPlan.date) private var plans: [ProjectPlan]
    @AppStorage("boughtToPantry") private var boughtToPantry = true
    @AppStorage("storeOrder") private var savedStoreOrder = ""
    @State private var search = ""
    @State private var boughtCount = 0
    @State private var addedCount = 0
    /// The food we're asking "How much?" for.
    @State private var askingAmount: String?
    @State private var undo: ShoppingActions.Undo?
    @State private var editingAmount: ShoppingItem?
    @State private var amountText = ""
    @State private var isEditingLayout = false
    @State private var isShopping = false
    @State private var isPickingStore = false
    @State private var storeRefresh = 0
    @State private var pasteMessage: String?
    @FocusState private var searchFocused: Bool
    /// Saved offers; reading them through AppStorage redraws the list when they change.
    @AppStorage(SavedOffers.key) private var offersData = Data()

    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 10)]

    private var toBuy: [ShoppingItem] { allItems.filter { !$0.done } }
    private var recent: [ShoppingItem] {
        allItems.filter(\.done).sorted { $0.changedAt > $1.changedAt }.prefix(12).map { $0 }
    }
    private var storeOrder: [String] { GroceryCatalog.storeOrder(saved: savedStoreOrder) }
    /// To-buy items grouped by category, in the order you walk through your supermarket.
    private var sections: [(name: String, items: [ShoppingItem])] {
        ShoppingActions.sections(toBuy, storeOrder: storeOrder)
    }
    private var suggestions: [String] {
        ShoppingSuggestions.make(plans: plans, pantry: pantry, onList: toBuy.map(\.name))
    }
    private var trimmedSearch: String { search.trimmingCharacters(in: .whitespaces) }
    private var listText: String { ShoppingListText.make(toBuy.map { ($0.name, $0.amount) }) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if trimmedSearch.isEmpty {
                    listContent
                } else {
                    searchResults
                }
            }
            .padding()
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaBar(edge: .bottom) {
            VStack(spacing: 8) {
                if let undo { undoBar(undo) }
                searchBar
            }
            .animation(.snappy, value: undo?.id)
        }
        // A firm tap when something goes in the basket, a light one when it's added to the list.
        .sensoryFeedback(.impact(weight: .heavy, intensity: 1), trigger: boughtCount)
        .sensoryFeedback(.impact(weight: .light), trigger: addedCount)
        .amountPrompt(for: $askingAmount) { name, amount in add(name, amount: amount) }
        .task(id: undo?.id) {
            // The undo offer disappears after a few seconds.
            guard undo != nil else { return }
            try? await Task.sleep(for: .seconds(6))
            undo = nil
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) { optionsMenu }
        }
        .alert("Amount", isPresented: Binding(get: { editingAmount != nil }, set: { if !$0 { editingAmount = nil } })) {
            TextField("e.g. 2× or 500 g", text: $amountText)
            Button("Save") { editingAmount?.amount = amountText.trimmingCharacters(in: .whitespaces) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(editingAmount?.name ?? "")
        }
        .alert("Paste a list", isPresented: Binding(get: { pasteMessage != nil }, set: { if !$0 { pasteMessage = nil } })) {
            Button("OK") {}
        } message: {
            Text(pasteMessage ?? "")
        }
        .sheet(isPresented: $isEditingLayout) { StoreLayoutView(saved: $savedStoreOrder) }
        .fullScreenCover(isPresented: $isShopping) { ShoppingModeView() }
        .sheet(isPresented: $isPickingStore, onDismiss: { storeRefresh += 1 }) { StorePickerView() }
        .onChange(of: toBuy.count, initial: true) {
            StoreReminder.update(itemCount: toBuy.count)
            ShoppingSnapshot.save(toBuy)
        }
    }

    private var optionsMenu: some View {
        Menu("Options", systemImage: "ellipsis") {
            if !toBuy.isEmpty {
                ShareLink("Send list to a friend", item: listText)
            }
            Button("Paste a list", systemImage: "doc.on.clipboard", action: pasteList)
            Divider()
            Button("Store layout", systemImage: "arrow.up.arrow.down") { isEditingLayout = true }
            Toggle("Bought items go to Pantry", systemImage: "tray.and.arrow.down", isOn: $boughtToPantry)
            if !recent.isEmpty {
                Divider()
                Button("Clear recently used", systemImage: "clock.arrow.circlepath", role: .destructive) {
                    for item in allItems where item.done { context.delete(item) }
                }
            }
        }
    }

    // MARK: Main list

    @ViewBuilder private var listContent: some View {
        StoreCard(refresh: storeRefresh) { isPickingStore = true }

        if sections.isEmpty {
            VStack(spacing: 8) {
                Text("🧺").font(.system(size: 56)).accessibilityHidden(true)
                Text("Nothing to buy").font(.title3.bold())
                Text("Type below what you need, like “2 milk” or “500 g mince”, or pick something you bought before.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 24)
        } else {
            Button {
                isShopping = true
            } label: {
                Label("Start shopping · \(toBuy.count) item\(toBuy.count == 1 ? "" : "s")", systemImage: "cart")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .tint(Color.shopTile)       // darker green so the white text stays readable
            .controlSize(.large)
            .accessibilityHint("Big tiles, and the screen stays on while you shop")
        }

        ForEach(sections, id: \.name) { section in
            VStack(alignment: .leading, spacing: 10) {
                sectionHeader(section.name)
                LazyVGrid(columns: columns, spacing: 10) {
                    let offers = OfferMatching.current(offersData: offersData)
                    ForEach(section.items) { item in
                        let offer = OfferMatching.offer(for: item.name, chain: offers.chain, in: offers.offers)
                        ShopTile(name: item.name, amount: item.amount, style: .toBuy, offerChain: offer?.chain) { buy(item) }
                            .contextMenu {
                                Button("Change amount", systemImage: "number") {
                                    amountText = item.amount
                                    editingAmount = item
                                }
                                Button("Remove from list", systemImage: "trash", role: .destructive) {
                                    context.delete(item)
                                }
                            }
                            .accessibilityHint("Marks as bought")
                    }
                }
            }
        }

        if !suggestions.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("You'll probably need").font(.headline)
                Text("From your planned meals and food that runs out soon.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(suggestions, id: \.self) { name in
                            let emoji = GroceryCatalog.emoji(for: name)
                            Button { askingAmount = name } label: {
                                if emoji == "🛒" { Label(name, systemImage: "plus") } else { Text("\(emoji) \(name)") }
                            }
                            .buttonStyle(.glass)
                            .accessibilityLabel("Add \(name)")
                        }
                    }
                    .padding(.vertical, 4)
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
            }
        }

        if !recent.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Recently used").font(.headline)
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(recent) { item in
                        ShopTile(name: item.name, amount: item.amount, style: .recent) { askingAmount = item.name }
                            .contextMenu {
                                Button("Forget", systemImage: "trash", role: .destructive) { context.delete(item) }
                            }
                            .accessibilityHint("Adds it to the list again")
                    }
                }
            }
        }

        VStack(alignment: .leading, spacing: 10) {
            Text("Browse").font(.headline)
            VStack(spacing: 0) {
                let ordered = storeOrder.compactMap { name in GroceryCatalog.categories.first { $0.name == name } }
                ForEach(ordered) { category in
                    NavigationLink {
                        CategoryGrid(category: category)
                    } label: {
                        HStack {
                            Text(category.emoji).accessibilityHidden(true)
                            Text(category.name)
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 12)
                        .padding(.horizontal)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    if category.id != ordered.last?.id { Divider().padding(.leading) }
                }
            }
            .glassEffect(in: .rect(cornerRadius: 20))
        }
    }

    private func sectionHeader(_ name: String) -> some View {
        let emoji = GroceryCatalog.categories.first { $0.name == name }?.emoji ?? "🛒"
        return Text("\(emoji) \(name)")
            .font(.headline)
            .accessibilityAddTraits(.isHeader)
    }

    private func undoBar(_ undo: ShoppingActions.Undo) -> some View {
        HStack {
            Text("\(undo.name) bought").font(.subheadline.weight(.semibold))
            Spacer()
            Button("Undo") {
                withAnimation(.snappy) { ShoppingActions.revert(undo, in: context) }
                self.undo = nil
            }
            .fontWeight(.bold)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .glassEffect(in: .capsule)
        .padding(.horizontal)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .accessibilityElement(children: .combine)
    }

    // MARK: Search

    private var searchResults: some View {
        let typed = GroceryInput.parse(trimmedSearch)
        let matches = GroceryCatalog.search(typed.name)
        let exact = matches.contains { $0.name.caseInsensitiveCompare(typed.name) == .orderedSame }
        return VStack(alignment: .leading, spacing: 10) {
            Text("Tap to add").font(.headline)
            LazyVGrid(columns: columns, spacing: 10) {
                if !exact && !typed.name.isEmpty {
                    // Whatever was typed, even if it's not in the catalog.
                    ShopTile(name: typed.name, amount: typed.amount, style: .add) {
                        // "2 milk" already says how much; otherwise ask.
                        if typed.amount.isEmpty { askingAmount = typed.name } else { add(trimmedSearch) }
                        search = ""
                    }
                }
                ForEach(matches) { match in
                    let onList = toBuy.contains { $0.name.caseInsensitiveCompare(match.name) == .orderedSame }
                    ShopTile(name: match.name, amount: typed.amount, style: onList ? .toBuy : .catalog) {
                        if typed.amount.isEmpty { askingAmount = match.name } else { add(match.name, amount: typed.amount) }
                        search = ""
                    }
                }
            }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("I need… (e.g. 2 milk)", text: $search)
                .focused($searchFocused)
                .submitLabel(.done)
                .onSubmit {
                    guard !trimmedSearch.isEmpty else { return }
                    add(trimmedSearch)
                    search = ""
                }
            if !search.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { search = "" }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .glassEffect(in: .capsule)
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    // MARK: Actions

    /// Adds what was typed ("2 milk"), or brings back a bought item instead of duplicating it.
    private func add(_ text: String, amount: String? = nil) {
        let parsed = GroceryInput.parse(text)
        withAnimation(.snappy) {
            ShoppingActions.add(parsed.name, amount: amount ?? parsed.amount, existing: allItems, in: context)
        }
        addedCount += 1
    }

    private func buy(_ item: ShoppingItem) {
        withAnimation(.snappy) {
            undo = ShoppingActions.buy(item, pantry: pantry, toPantry: boughtToPantry, in: context)
        }
        boughtCount += 1
    }

    private func pasteList() {
        let items = ShoppingListText.parse(UIPasteboard.general.string ?? "")
        guard !items.isEmpty else {
            pasteMessage = "Copy a shopping list first (one item per line), then tap “Paste a list” again."
            return
        }
        withAnimation(.snappy) {
            for item in items {
                ShoppingActions.add(item.name, amount: item.amount, existing: allItems, in: context)
            }
        }
        pasteMessage = "Added \(items.count) item\(items.count == 1 ? "" : "s") to your list."
    }
}

/// Adding, buying and undoing, shared by the list and shopping mode.
enum ShoppingActions {
    struct Undo: Equatable {
        let id = UUID()
        let item: ShoppingItem
        let pantryItem: PantryItem?
        var name: String { item.name }
        static func == (a: Undo, b: Undo) -> Bool { a.id == b.id }
    }

    static func sections(_ items: [ShoppingItem], storeOrder: [String]) -> [(name: String, items: [ShoppingItem])] {
        Dictionary(grouping: items) { GroceryCatalog.section(name: $0.name, aisle: $0.aisle) }
            .map { (name: $0.key, items: $0.value.sorted { $0.name < $1.name }) }
            .sorted { GroceryCatalog.order(of: $0.name, in: storeOrder) < GroceryCatalog.order(of: $1.name, in: storeOrder) }
    }

    static func add(_ name: String, amount: String, existing: [ShoppingItem], in context: ModelContext) {
        guard !name.isEmpty else { return }
        if let item = existing.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            item.done = false
            item.changedAt = .now
            if !amount.isEmpty { item.amount = amount }
        } else {
            let item = ShoppingItem(name: name, aisle: GroceryCatalog.category(for: name))
            item.amount = amount
            context.insert(item)
        }
    }

    /// Ticks the item off and (optionally) puts it in the pantry. Returns what's needed to undo it.
    static func buy(_ item: ShoppingItem, pantry: [PantryItem], toPantry: Bool, in context: ModelContext) -> Undo {
        item.done = true
        item.changedAt = .now
        let section = GroceryCatalog.section(name: item.name, aisle: item.aisle)
        // Household things (toilet paper…) aren't food, so they don't go in the pantry.
        guard toPantry, section != "Household",
              !pantry.contains(where: { $0.name.caseInsensitiveCompare(item.name) == .orderedSame }) else {
            return Undo(item: item, pantryItem: nil)
        }
        let place = GroceryCatalog.pantryPlace(for: section)
        // Gets a cautious estimated use-by date (marked "~"), which you can change at home.
        let pantryItem = PantryLogic.makeItem(name: item.name, place: place)
        context.insert(pantryItem)
        return Undo(item: item, pantryItem: pantryItem)
    }

    static func revert(_ undo: Undo, in context: ModelContext) {
        undo.item.done = false
        undo.item.changedAt = .now
        if let pantryItem = undo.pantryItem { context.delete(pantryItem) }
    }
}

/// Drag the aisles into the order you walk through your own supermarket.
struct StoreLayoutView: View {
    @Binding var saved: String
    @Environment(\.dismiss) private var dismiss
    @State private var order: [String] = []

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(order, id: \.self) { name in
                        let emoji = GroceryCatalog.categories.first { $0.name == name }?.emoji ?? ""
                        Text("\(emoji)  \(name)")
                    }
                    .onMove { order.move(fromOffsets: $0, toOffset: $1) }
                } footer: {
                    Text("Drag the aisles into the order you pass them in your shop. Your list is sorted the same way.")
                }
                Section {
                    Button("Reset to default") { order = GroceryCatalog.categories.map(\.name) }
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Store layout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saved = order.joined(separator: "|")
                        dismiss()
                    }
                }
            }
        }
        .onAppear { order = GroceryCatalog.storeOrder(saved: saved) }
    }
}

/// Full screen while you're in the shop: two big tiles per row, screen stays on,
/// bought items stay visible (faded) so a wrong tap is undone by tapping again.
struct ShoppingModeView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \ShoppingItem.name) private var allItems: [ShoppingItem]
    @Query private var pantry: [PantryItem]
    @AppStorage("boughtToPantry") private var boughtToPantry = true
    @AppStorage("storeOrder") private var savedStoreOrder = ""
    /// The items that were on the list when shopping started.
    @AppStorage("genres") private var genres = ""
    @State private var tripIDs: Set<PersistentIdentifier> = []
    @State private var undos: [PersistentIdentifier: ShoppingActions.Undo] = [:]
    @State private var boughtCount = 0
    @AppStorage(SavedOffers.key) private var offersData = Data()

    private var tripItems: [ShoppingItem] { allItems.filter { tripIDs.contains($0.persistentModelID) } }
    private var doneCount: Int { tripItems.filter(\.done).count }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    ProgressView(value: Double(doneCount), total: Double(max(tripItems.count, 1)))
                        .tint(Mode.shop.color)
                    ForEach(ShoppingActions.sections(tripItems, storeOrder: GroceryCatalog.storeOrder(saved: savedStoreOrder)),
                            id: \.name) { section in
                        VStack(alignment: .leading, spacing: 12) {
                            Text(section.name).font(.title3.bold()).accessibilityAddTraits(.isHeader)
                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                                      spacing: 12) {
                                let offers = OfferMatching.current(offersData: offersData)
                                ForEach(section.items) { item in
                                    let offer = item.done ? nil
                                        : OfferMatching.offer(for: item.name, chain: offers.chain, in: offers.offers)
                                    ShopTile(name: item.name, amount: item.amount,
                                             style: item.done ? .recent : .toBuy, large: true,
                                             offerChain: offer?.chain) { toggle(item) }
                                        .opacity(item.done ? 0.5 : 1)
                                        .overlay(alignment: .topTrailing) {
                                            if item.done {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .font(.title2)
                                                    .foregroundStyle(Mode.shop.color)
                                                    .padding(8)
                                            }
                                        }
                                        .accessibilityValue(item.done ? "In basket" : "")
                                        .accessibilityHint(item.done ? "Puts it back on the list" : "Marks as in your basket")
                                }
                            }
                        }
                    }
                    if !tripItems.isEmpty && doneCount == tripItems.count {
                        Text("🎉 All done!").font(.largeTitle.bold()).frame(maxWidth: .infinity)
                    }
                }
                .padding()
            }
            .background { LiquidBackground(color: Mode.shop.color) }
            .navigationTitle("\(doneCount) of \(tripItems.count) in basket")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    MusicMenu(phases: [PlaylistPhase.shopping(genres: genres)])
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .sensoryFeedback(.impact(weight: .heavy, intensity: 1), trigger: boughtCount)
        }
        .onAppear {
            tripIDs = Set(allItems.filter { !$0.done }.map(\.persistentModelID))
            UIApplication.shared.isIdleTimerDisabled = true      // keep the screen on in the shop
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private func toggle(_ item: ShoppingItem) {
        withAnimation(.snappy) {
            if item.done, let undo = undos[item.persistentModelID] {
                ShoppingActions.revert(undo, in: context)
                undos[item.persistentModelID] = nil
            } else if !item.done {
                undos[item.persistentModelID] = ShoppingActions.buy(item, pantry: pantry, toPantry: boughtToPantry, in: context)
                boughtCount += 1
            }
        }
    }
}

/// One square tile with a big emoji and the name.
struct ShopTile: View {
    enum Style { case toBuy, recent, catalog, add }
    let name: String
    var amount = ""
    let style: Style
    /// Bigger version for shopping mode.
    var large = false
    /// Your chain, when this item is on offer there this week.
    var offerChain: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Text(style == .add ? "➕" : GroceryCatalog.emoji(for: name))
                    .font(.system(size: large ? 48 : 34))
                    .accessibilityHidden(true)
                Text(style == .add ? "Add “\(name)”" : name)
                    .font((large ? Font.headline : .footnote).weight(.semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                if !amount.isEmpty {
                    // How much to buy, as a small badge.
                    Text(amount)
                        .font((large ? Font.subheadline : .caption).weight(.bold).monospacedDigit())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(style == .toBuy ? AnyShapeStyle(.white.opacity(0.25)) : AnyShapeStyle(.fill.secondary),
                                    in: .capsule)
                }
                if let offerChain { OfferTag(chain: offerChain, large: large) }
            }
            .foregroundStyle(style == .toBuy ? Color.white : Color.primary)
            .frame(maxWidth: .infinity, minHeight: large ? 140 : 96)
            .padding(6)
            .background(background, in: .rect(cornerRadius: 18))
            .contentShape(.rect(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(style == .toBuy ? .isSelected : [])
    }

    private var accessibilityText: String {
        if style == .add { return "Add \(name)" }
        let text = amount.isEmpty ? name : "\(amount) \(name)"
        return offerChain.map { "\(text), on offer at \($0)" } ?? text
    }

    private var background: AnyShapeStyle {
        switch style {
        case .toBuy: AnyShapeStyle(Color.shopTile)
        case .recent, .catalog: AnyShapeStyle(.fill.tertiary)
        case .add: AnyShapeStyle(Color.shopTile.opacity(0.15))
        }
    }
}

/// All catalog items of one category. Green tiles are on the list; tap to add or remove.
struct CategoryGrid: View {
    let category: GroceryCategory
    @Environment(\.modelContext) private var context
    @Query private var allItems: [ShoppingItem]
    @State private var askingAmount: String?
    @State private var addedCount = 0

    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 10)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(category.items) { grocery in
                    let existing = allItems.first { $0.name.caseInsensitiveCompare(grocery.name) == .orderedSame }
                    let onList = existing.map { !$0.done } ?? false
                    ShopTile(name: grocery.name, amount: onList ? existing?.amount ?? "" : "",
                             style: onList ? .toBuy : .catalog) {
                        if let existing, onList {
                            withAnimation(.snappy) { context.delete(existing) }   // on the list → take it off
                        } else {
                            askingAmount = grocery.name                           // ask how much, then add
                        }
                    }
                    .accessibilityHint(onList ? "Removes it from the list" : "Adds it to the list")
                }
            }
            .padding()
        }
        .background { LiquidBackground(color: Mode.shop.color) }
        .sensoryFeedback(.impact(weight: .light), trigger: addedCount)
        .amountPrompt(for: $askingAmount) { name, amount in
            withAnimation(.snappy) { ShoppingActions.add(name, amount: amount, existing: allItems, in: context) }
            addedCount += 1
        }
        .navigationTitle("\(category.emoji) \(category.name)")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// "How much milk?" with the amounts people usually buy, plus your own amount or none.
struct AmountPrompt: ViewModifier {
    @Binding var food: String?
    let onPick: (_ name: String, _ amount: String) -> Void
    @State private var typingFor: String?
    @State private var typed = ""

    func body(content: Content) -> some View {
        content
            .confirmationDialog("How much \(food?.lowercased() ?? "")?",
                                isPresented: Binding(get: { food != nil }, set: { if !$0 { food = nil } }),
                                titleVisibility: .visible, presenting: food) { name in
                ForEach(CommonAmounts.options(for: name), id: \.self) { amount in
                    Button(amount) { onPick(name, amount) }
                }
                Button("Other amount…") {
                    typed = ""
                    typingFor = name
                }
                Button("Just add it") { onPick(name, "") }
                Button("Cancel", role: .cancel) {}
            }
            .alert("How much \(typingFor?.lowercased() ?? "")?",
                   isPresented: Binding(get: { typingFor != nil }, set: { if !$0 { typingFor = nil } })) {
                TextField("e.g. 3 or 750 g", text: $typed)
                Button("Add") {
                    guard let name = typingFor else { return }
                    let text = typed.trimmingCharacters(in: .whitespaces)
                    // "3" becomes "3×", "750g" becomes "750 g", like when you type "3 apples".
                    let parsed = GroceryInput.parse("\(text) \(name)").amount
                    onPick(name, parsed.isEmpty ? text : parsed)
                }
                Button("Cancel", role: .cancel) {}
            }
    }
}

extension View {
    func amountPrompt(for food: Binding<String?>, onPick: @escaping (_ name: String, _ amount: String) -> Void) -> some View {
        modifier(AmountPrompt(food: food, onPick: onPick))
    }
}

#Preview("Shopping list") {
    let container = try! ModelContainer(for: Meal.self, PantryItem.self, ShoppingItem.self, ProjectPlan.self,
                                        configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    SampleData.insert(into: container.mainContext)
    return NavigationStack {
        ShoppingList()
            .background { LiquidBackground(color: Mode.shop.color) }
    }
    .tint(Mode.shop.color)
    .modelContainer(container)
}

#Preview("With offers") {
    let container = try! ModelContainer(for: Meal.self, PantryItem.self, ShoppingItem.self, ProjectPlan.self,
                                        configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    SampleData.insert(into: container.mainContext)
    container.mainContext.insert(ShoppingItem(name: "Milk", aisle: "Dairy & Eggs"))
    MyStore.saved = MyStore(name: "REWE City", latitude: 52.52, longitude: 13.40)
    SavedOffers().save([StoreOffer(chain: "REWE", product: "Weihenstephan H-Milch", item: "Milk", validFrom: .now,
                                   validUntil: OfferDates.comingSaturday(), source: .demo),
                        StoreOffer(chain: "REWE", product: "Rispentomaten", item: "Tomatoes", validFrom: .now,
                                   validUntil: OfferDates.comingSaturday(), source: .demo)])
    return NavigationStack {
        ShoppingList()
            .background { LiquidBackground(color: Mode.shop.color) }
    }
    .tint(Mode.shop.color)
    .modelContainer(container)
}
