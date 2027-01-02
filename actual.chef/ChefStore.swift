//
//  ChefStore.swift
//  MyApp
//
//  One shared database for the app and for Siri, plus the list snapshot the widget reads.
//

import Foundation
import SwiftData
import WidgetKit

enum ChefStore {
    /// Shared so Siri adding an item shows up on screen right away.
    static let container: ModelContainer = {
        do {
            return try ModelContainer(for: Gadget.self, PantryItem.self, ShoppingItem.self,
                                      Meal.self, ProjectPlan.self, FriendRating.self, ProjectMessage.self,
                                      Suggestion.self, ScanLesson.self)
        } catch {
            fatalError("Couldn't open Chef's database: \(error)")
        }
    }()

    /// Everything that should happen after the shopping list changed outside the list screen (e.g. via Siri).
    static func shoppingListChanged(in context: ModelContext) {
        let toBuy = (try? context.fetch(FetchDescriptor<ShoppingItem>(predicate: #Predicate { !$0.done }))) ?? []
        ShoppingSnapshot.save(toBuy)
        StoreReminder.update(itemCount: toBuy.count)
    }
}

/// A copy of the shopping list in the shared App Group, for the home-screen widget.
enum ShoppingSnapshot {
    static let appGroup = "group.com.linokaethner.chef"
    static let key = "shoppingList"

    struct Item: Codable, Equatable {
        let name: String
        let amount: String
        let emoji: String
    }

    static func save(_ toBuy: [ShoppingItem]) {
        let order = GroceryCatalog.storeOrder(saved: UserDefaults.standard.string(forKey: "storeOrder") ?? "")
        let items = ShoppingActions.sections(toBuy, storeOrder: order).flatMap(\.items)
            .map { Item(name: $0.name, amount: $0.amount, emoji: GroceryCatalog.emoji(for: $0.name)) }
        guard let defaults = UserDefaults(suiteName: appGroup),
              let data = try? JSONEncoder().encode(items),
              defaults.data(forKey: key) != data else { return }
        defaults.set(data, forKey: key)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
