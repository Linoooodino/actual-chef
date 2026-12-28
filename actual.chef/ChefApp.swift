import SwiftUI
import SwiftData

@main
struct ChefApp: App {
    var body: some Scene {
        WindowGroup { RootView() }
            .modelContainer(for: [Gadget.self, PantryItem.self, ShoppingItem.self,
                                  Meal.self, ProjectPlan.self, FriendRating.self])
    }
}
