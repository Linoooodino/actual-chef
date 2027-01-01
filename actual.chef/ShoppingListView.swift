//
//  ShoppingListView.swift
//  MyApp
//
//  Shopping list as big tappable tiles, grouped in store order.
//  Tap a tile when it's in your basket; tap a recent one to need it again.
//

import SwiftUI
import SwiftData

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
    private var listText: String { ShoppingListText.make(toBuy.map { ($0.name, AmountText.display($0.amount, in: .current)) }) }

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
        .amountPrompt(for: $askingAmount) { name, amount in
            add(name, amount: amount)
            search = ""
        }
        .task(id: undo?.id) {
            // The undo offer disappears after a few seconds.
            guard undo != nil else { return }
            try? await Task.sleep(for: .seconds(6))
            undo = nil
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) { optionsMenu }
        }
        // Touch and hold a food on the list: "How much?" for that food.
        .fullScreenCover(item: $editingAmount) { item in
            AmountCard(name: item.name, editing: true, current: item.amount, onRemove: {
                editingAmount = nil
                withAnimation(.snappy) { context.delete(item) }
            }) { amount in
                editingAmount = nil
                if let amount { item.amount = amount }
            }
            .presentationBackground(.clear)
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
            .tint(Mode.shop.color)
            .foregroundStyle(Mode.shop.onAccent)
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
                        ShopTile(name: item.name, amount: item.amount, style: .toBuy, offerChain: offer?.chain,
                                 onLongPress: { editingAmount = item }) { buy(item) }
                            .accessibilityHint("Marks as bought. Touch and hold to change how much.")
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
                            Button { askingAmount = name } label: {
                                // Only foods with neither a drawing nor an emoji keep the plus.
                                if FoodArt.match(name) == nil && GroceryCatalog.emoji(for: name) == "🛒" {
                                    Label(name, systemImage: "plus")
                                } else {
                                    HStack(spacing: 6) {
                                        FoodIcon(name: name, size: 26)
                                        Text(name)
                                    }
                                }
                            }
                            .buttonStyle(.glass)
                            .modifier(AmountZoomSource(id: name))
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
                            AisleLabel(name: category.name)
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
        AisleLabel(name: name)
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
                        // "2 milk" already says how much; otherwise ask (the search clears once you've picked).
                        if typed.amount.isEmpty { ask(typed.name) } else { add(trimmedSearch); search = "" }
                    }
                }
                ForEach(matches) { match in
                    let onList = toBuy.contains { $0.name.caseInsensitiveCompare(match.name) == .orderedSame }
                    ShopTile(name: match.name, amount: typed.amount, style: onList ? .toBuy : .catalog) {
                        if typed.amount.isEmpty { ask(match.name) } else { add(match.name, amount: typed.amount); search = "" }
                    }
                }
            }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("I need… (e.g. 2 milk)", text: $search, prompt: Text("I need… (e.g. 2 milk)").foregroundStyle(Color.inkSecondary))
                .focused($searchFocused)
                .submitLabel(.done)
                .onSubmit {
                    guard !trimmedSearch.isEmpty else { return }
                    let typed = GroceryInput.parse(trimmedSearch)
                    // No amount typed: ask "How much?" like a tap on the tile.
                    if typed.amount.isEmpty { ask(typed.name) } else { add(trimmedSearch); search = "" }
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
    /// Opens "How much?" for a food; the keyboard goes away first so the card has room.
    private func ask(_ name: String) {
        searchFocused = false
        askingAmount = name
    }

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
        let pantryItem = PantryLogic.makeItem(name: item.name, place: place, amount: item.amount)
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
                Group {
                    Section {
                        ForEach(order, id: \.self) { name in
                            AisleLabel(name: name)
                        }
                        .onMove { order.move(fromOffsets: $0, toOffset: $1) }
                    } footer: {
                        Text("Drag the aisles into the order you pass them in your shop. Your list is sorted the same way.")
                    }
                    Section {
                        Button("Reset to default") { order = GroceryCatalog.categories.map(\.name) }
                    }
                }
                .listRowBackground(Color.paintCard)
            }
            .paintedList(.shop)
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
            .background { PaintedWall(mode: .shop) }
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
    @AppStorage("units") private var units = UnitSystem.localDefault.rawValue
    enum Style { case toBuy, recent, catalog, add }
    let name: String
    var amount = ""
    let style: Style
    /// Bigger version for shopping mode.
    var large = false
    /// Your chain, when this item is on offer there this week.
    var offerChain: String? = nil
    /// A long press (e.g. "How much?" for food already on the list). The tap then doesn't also fire.
    var onLongPress: (() -> Void)? = nil
    let action: () -> Void
    @State private var longPressed = false

    var body: some View {
        Button {
            if longPressed { longPressed = false; return }
            action()
        } label: {
            VStack(spacing: 6) {
                Group {
                    if style == .add, FoodArt.match(name) != nil {
                        // Typed food with a drawing: show it, with a small plus.
                        FoodIcon(name: name, size: large ? 72 : 52)
                            .overlay(alignment: .bottomTrailing) {
                                Image(systemName: "plus.circle.fill")
                                    .font(large ? .title2 : .title3)
                                    .foregroundStyle(Mode.shop.color)
                                    .background(.background, in: .circle)
                            }
                    } else if style == .add {
                        Text("➕").font(.system(size: large ? 48 : 34))
                    } else {
                        FoodIcon(name: name, size: large ? 72 : 52)
                    }
                }
                .accessibilityHidden(true)
                Text(style == .add ? "Add “\(name)”" : name)
                    .font((large ? Font.headline : .footnote).weight(.semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                if !amount.isEmpty {
                    // How much to buy, as a small badge.
                    Text(AmountText.display(amount, in: UnitSystem(rawValue: units) ?? .metric))
                        .font((large ? Font.subheadline : .caption).weight(.bold).monospacedDigit())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(style == .toBuy ? AnyShapeStyle(Mode.shop.onAccent.opacity(0.2)) : AnyShapeStyle(.fill.secondary),
                                    in: .capsule)
                }
                if let offerChain { OfferTag(chain: offerChain, large: large) }
            }
            .foregroundStyle(style == .toBuy ? Mode.shop.onAccent : Color.primary)
            .frame(maxWidth: .infinity, minHeight: large ? 140 : 96)
            .padding(6)
            .background(background, in: .rect(cornerRadius: 18))
            .contentShape(.rect(cornerRadius: 18))
        }
        .buttonStyle(.plain)
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in
            guard let onLongPress else { return }
            longPressed = true
            onLongPress()
        }, isEnabled: onLongPress != nil)
        .sensoryFeedback(.impact(weight: .medium), trigger: longPressed) { _, new in new }
        .modifier(AmountZoomSource(id: name))
        .accessibilityActions {
            if let onLongPress { Button("Change amount", action: onLongPress) }
        }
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
        case .toBuy: AnyShapeStyle(Mode.shop.color)
        case .recent, .catalog: AnyShapeStyle(.fill.tertiary)
        case .add: AnyShapeStyle(Mode.shop.color.opacity(0.15))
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
        .background { PaintedWall(mode: .shop) }
        .sensoryFeedback(.impact(weight: .light), trigger: addedCount)
        .amountPrompt(for: $askingAmount) { name, amount in
            withAnimation(.snappy) { ShoppingActions.add(name, amount: amount, existing: allItems, in: context) }
            addedCount += 1
        }
        .navigationTitle(category.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // The aisle's drawing next to its name in the bar.
            ToolbarItem(placement: .principal) {
                AisleLabel(name: category.name).font(.headline)
            }
        }
    }
}

#Preview("Shopping list") {
    let container = try! ModelContainer(for: Meal.self, ProjectMessage.self, PantryItem.self, ShoppingItem.self, ProjectPlan.self,
                                        configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    SampleData.insert(into: container.mainContext)
    return NavigationStack {
        ShoppingList()
            .background { PaintedWall(mode: .shop) }
    }
    .tint(Mode.shop.color)
    .modelContainer(container)
}

#Preview("With offers") {
    let container = try! ModelContainer(for: Meal.self, ProjectMessage.self, PantryItem.self, ShoppingItem.self, ProjectPlan.self,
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
            .background { PaintedWall(mode: .shop) }
    }
    .tint(Mode.shop.color)
    .modelContainer(container)
}

/// An aisle's name with its drawing in front (28 pt). Without a drawing, just the name.
struct AisleLabel: View {
    let name: String

    var body: some View {
        HStack(spacing: 8) {
            if let food = FoodArt.food(forCategory: name) {
                FoodIcon(name: food, size: 28)
            }
            Text(name)
        }
    }
}
