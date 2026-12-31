//
//  SampleData.swift
//  MyApp
//

import Foundation
import SwiftData
import UIKit

/// Demo content so screens are not empty when showing the app.
enum SampleData {
    static func insert(into context: ModelContext) {
        let day: TimeInterval = 24 * 60 * 60

        let pasta = Meal(title: "Tomato & Basil Pasta", date: .now.addingTimeInterval(-2 * day), steps: [
            PlanStep(text: "Boil a big pot of salted water"),
            PlanStep(text: "Cook the spaghetti", minutes: 10),
            PlanStep(text: "Fry the garlic in olive oil", minutes: 2,
                     senseQuestion: "Does the garlic smell nutty and look golden?"),
            PlanStep(text: "Add the tomatoes and simmer", minutes: 8),
            PlanStep(text: "Toss pasta with sauce and fresh basil"),
        ])
        pasta.stars = 5
        pasta.feedback = "Perfect weeknight dinner. More garlic next time!"
        pasta.senseNotes = [SenseNote(question: "Does the garlic smell nutty and look golden?",
                                      answer: "Yes, took about 90 seconds")]
        pasta.ratings = [FriendRating(friend: "Mia", stars: 5, comment: "Best pasta ever")]

        let curry = Meal(title: "Chickpea Curry", date: .now.addingTimeInterval(-6 * day), steps: [
            PlanStep(text: "Fry onion until soft", minutes: 6,
                     senseQuestion: "Are the onions see-through and sweet smelling?"),
            PlanStep(text: "Stir in curry paste", minutes: 1),
            PlanStep(text: "Add chickpeas and coconut milk, simmer", minutes: 15),
            PlanStep(text: "Serve with rice and coriander"),
        ])
        curry.stars = 4
        curry.feedback = "A bit too spicy for the kids."
        curry.ratings = [FriendRating(friend: "Sam", stars: 4, comment: "Loved it, but spicy!"),
                         FriendRating(friend: "Mia", stars: 3, comment: "Needed more rice")]

        let pancakes = Meal(title: "Blueberry Pancakes", date: .now, steps: [
            PlanStep(text: "Whisk flour, milk, egg and sugar"),
            PlanStep(text: "Fry small pancakes", minutes: 2, senseQuestion: "Are bubbles popping on top?"),
            PlanStep(text: "Serve with blueberries and maple syrup"),
        ])
        pancakes.stars = 4
        pancakes.feedback = "Fluffy! Next time a little less sugar."

        pasta.photo = photo("🍝", top: UIColor.systemOrange, bottom: UIColor.systemRed)
        curry.photo = photo("🍛", top: UIColor.systemYellow, bottom: UIColor.systemOrange)
        pancakes.photo = photo("🥞", top: UIColor.systemTeal, bottom: UIColor.systemBlue)

        [pasta, curry, pancakes].forEach(context.insert)

        // Demo chats for the Friends tab (only from this "sample data" button, never made up for real dishes).
        pasta.cookedWith = ["Mia"]
        let garlic = ProjectMessage(text: "More garlic next time?", date: .now.addingTimeInterval(-2 * day + 3 * 3600))
        context.insert(garlic)
        pasta.messages = [garlic]

        // Planned meals for the next days, shown in Journal > History.
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: .now) ?? .now
        let inThreeDays = calendar.date(byAdding: .day, value: 3, to: .now) ?? .now
        let pizza = ProjectPlan(title: "Homemade Pizza", date: JournalCalendar.dinnerTime(on: tomorrow),
                                steps: [PlanStep(text: "Dough"), PlanStep(text: "Tomato sauce"), PlanStep(text: "Mozzarella")])
        context.insert(pizza)
        pizza.cookedWith = ["Mia", "Sam"]
        let basil = ProjectMessage(text: "Who brings basil?", date: .now.addingTimeInterval(-3600))
        context.insert(basil)
        pizza.messages = [basil]
        context.insert(ProjectPlan(title: "Sushi night with Mia", date: JournalCalendar.dinnerTime(on: inThreeDays)))

        let pantry: [PantryItem] = [
            PantryItem(name: "Milk", icon: "🥛", place: "Fridge", bestBy: .now.addingTimeInterval(3 * day)),
            PantryItem(name: "Eggs", icon: "🥚", place: "Fridge", bestBy: .now.addingTimeInterval(10 * day)),
            PantryItem(name: "Butter", icon: "🧈", place: "Fridge"),
            PantryItem(name: "Spaghetti", icon: "🍝", place: "Shelf"),
            PantryItem(name: "Chickpeas", icon: "🥫", place: "Shelf"),
            PantryItem(name: "Rice", icon: "🍚", place: "Shelf"),
            PantryItem(name: "Peas", icon: "🫛", place: "Freezer"),
        ]
        pantry.forEach(context.insert)

        let shopping: [ShoppingItem] = [
            ShoppingItem(name: "Tomatoes", aisle: "Fruit & Veg"),
            ShoppingItem(name: "Fresh basil", aisle: "Fruit & Veg"),
            ShoppingItem(name: "Parmesan", aisle: "Dairy & Eggs"),
            ShoppingItem(name: "Olive oil", aisle: "Pantry & Spices", done: true),
        ]
        shopping.forEach(context.insert)
    }

    /// A stand-in food photo: soft gradient with a big emoji, so demo polaroids aren't empty.
    private static func photo(_ emoji: String, top: UIColor, bottom: UIColor) -> Data? {
        let size = CGSize(width: 600, height: 600)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            let colors = [top.withAlphaComponent(0.55).cgColor, bottom.withAlphaComponent(0.75).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                context.cgContext.drawLinearGradient(gradient, start: .zero,
                                                     end: CGPoint(x: size.width, y: size.height), options: [])
            }
            let text = NSAttributedString(string: emoji, attributes: [.font: UIFont.systemFont(ofSize: 300)])
            let textSize = text.size()
            text.draw(at: CGPoint(x: (size.width - textSize.width) / 2, y: (size.height - textSize.height) / 2))
        }
        return image.jpegData(compressionQuality: 0.8)
    }
}
