//
//  ChefIntents.swift
//  MyApp
//
//  Siri and Shortcuts: "Add to my Chef list".
//

import AppIntents
import SwiftData

struct AddToShoppingListIntent: AppIntent {
    static let title: LocalizedStringResource = "Add to Shopping List"
    static let description = IntentDescription("Adds something to your Chef shopping list, like “2 milk”.")

    @Parameter(title: "Item", requestValueDialog: "What do you need?")
    var item: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let parsed = GroceryInput.parse(item.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !parsed.name.isEmpty else {
            return .result(dialog: "I didn't catch what to add.")
        }
        let context = ChefStore.container.mainContext
        let existing = try context.fetch(FetchDescriptor<ShoppingItem>())
        ShoppingActions.add(parsed.name, amount: parsed.amount, existing: existing, in: context)
        try context.save()
        ChefStore.shoppingListChanged(in: context)
        let what = parsed.amount.isEmpty ? parsed.name : "\(parsed.amount) \(parsed.name)"
        return .result(dialog: "Added \(what) to your Chef list.")
    }
}

struct ChefShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AddToShoppingListIntent(),
                    phrases: ["Add to my \(.applicationName) list",
                              "Add something to my \(.applicationName) shopping list",
                              "Put something on my \(.applicationName) list"],
                    shortTitle: "Add to List",
                    systemImageName: "cart.badge.plus")
    }
}
