//
//  FoodIcon.swift
//  The ink brush food drawings that replace the food emojis.
//

import SwiftUI

/// A food's drawing: patches of colour with brush lines on top.
/// The lines take the text colour around them, so they fit every theme, light and dark.
/// Foods without a drawing show their emoji.
struct FoodIcon: View {
    let name: String
    var size: CGFloat = 52
    /// Shown when there's no drawing, such as the icon saved with a pantry item.
    var fallback: String? = nil

    var body: some View {
        Group {
            if let food = FoodArt.match(name) {
                let asset = FoodArt.asset(for: food)
                ZStack {
                    Image(asset).resizable().scaledToFit()
                    Image(asset + "Ink").renderingMode(.template).resizable().scaledToFit()
                }
            } else {
                Text(fallback ?? GroceryCatalog.emoji(for: name))
                    .font(.system(size: size * 0.7))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Which foods have a drawing, and which drawing fits a typed name.
enum FoodArt {
    /// "Oat milk" is saved in Assets as "FoodOatMilk" (colour) and "FoodOatMilkInk" (lines).
    static func asset(for food: String) -> String {
        "Food" + food.split(separator: " ").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
    }

    /// The drawing for a shop aisle.
    static func food(forCategory category: String) -> String? {
        switch category {
        case "Fruit & Veg": "Broccoli"
        case "Bread & Bakery": "Bread"
        case "Dairy & Eggs": "Cheese"
        case "Meat & Fish": "Steak"
        case "Pantry & Spices": "Olive oil"
        case "Frozen": "Ice cream"
        case "Snacks & Sweets": "Cookies"
        case "Drinks": "Orange juice"
        case "Household": "Sponges"
        default: nil
        }
    }

    /// Names already looked up, so scrolling a long list doesn't search all drawings again for every tile.
    private static var remembered: [String: String?] = [:]

    /// The best drawing for a name: "Cherry tomatoes" finds Tomatoes, "tomato soup" finds Soup.
    /// Whole words only, so "unicorn" doesn't find Corn.
    static func match(_ text: String) -> String? {
        if let known = remembered[text] { return known }
        let found = findMatch(text)
        remembered[text] = found
        return found
    }

    private static func findMatch(_ text: String) -> String? {
        let raw = words(text)
        guard !raw.isEmpty else { return nil }
        let joined = raw.joined(separator: " ")
        if let exact = all.first(where: { $0.lowercased() == joined }) { return exact }

        let stems = raw.map(stem)
        var best: (food: String, score: [Int])?
        for entry in entries {
            guard entry.stems.allSatisfy({ stems.contains($0) }) else { continue }
            // More matching words win, then the later word, then the exact spelling.
            let position = entry.stems.compactMap { stems.lastIndex(of: $0) }.max() ?? 0
            let spelling = entry.words.allSatisfy({ raw.contains($0) }) ? 1 : 0
            let score = [entry.stems.count, position, spelling]
            if let current = best, !current.score.lexicographicallyPrecedes(score) { continue }
            best = (entry.food, score)
        }
        return best?.food
    }

    private struct Entry {
        let food: String
        let words: [String]
        let stems: [String]

        init(food: String, key: String) {
            self.food = food
            words = FoodArt.words(key)
            stems = words.map(FoodArt.stem)
        }
    }

    private static let entries: [Entry] =
        all.map { Entry(food: $0, key: $0) }
        + otherNames.sorted { $0.key < $1.key }.map { Entry(food: $0.value, key: $0.key) }

    private static func words(_ text: String) -> [String] {
        text.lowercased().split { !$0.isLetter }.map(String.init)
    }

    /// Singular and plural become the same: "cherries" and "cherry", "tomatoes" and "tomato".
    private static func stem(_ word: String) -> String {
        if word.hasSuffix("ies") { return String(word.dropLast(3)) + "y" }
        if word.hasSuffix("ie") { return String(word.dropLast(2)) + "y" }
        if ["oes", "ches", "shes"].contains(where: word.hasSuffix) { return String(word.dropLast(2)) }
        if word.hasSuffix("s") && !word.hasSuffix("ss") { return String(word.dropLast()) }
        return word
    }

    /// Every food with a drawing.
    static let all: [String] = [
        "Apples", "Bananas", "Lemons", "Tomatoes", "Potatoes", "Onions", "Garlic", "Carrots", "Avocado",
        "Salad", "Peppers", "Fresh basil", "Mushrooms", "Berries", "Bread", "Baguette", "Rolls",
        "Croissants", "Toast", "Wraps", "Milk", "Eggs", "Butter", "Cheese", "Parmesan", "Mozzarella",
        "Yogurt", "Cream", "Oat milk", "Chicken", "Minced meat", "Steak", "Bacon", "Salmon", "Shrimp",
        "Tofu", "Pasta", "Rice", "Flour", "Sugar", "Olive oil", "Salt", "Chopped tomatoes", "Chickpeas",
        "Stock", "Honey", "Peanut butter", "Cereal", "Frozen peas", "Ice cream", "Frozen pizza",
        "Frozen berries", "Fries", "Chocolate", "Crisps", "Cookies", "Nuts", "Popcorn", "Water",
        "Orange juice", "Coffee", "Tea", "Cola", "Wine", "Beer", "Toilet paper", "Kitchen roll", "Dish soap",
        "Bin bags", "Sponges", "Baking paper", "Pears", "Oranges", "Limes", "Strawberries", "Cherries",
        "Grapes", "Peaches", "Plums", "Pineapple", "Watermelon", "Mango", "Kiwis", "Coconut", "Raspberries",
        "Cucumber", "Courgettes", "Aubergines", "Broccoli", "Cauliflower", "Spinach", "Corn", "Beetroot",
        "Pumpkin", "Leeks", "Spring onions", "Chillies", "Ginger", "Asparagus", "Radishes", "Celery",
        "Sweet potatoes", "Green beans", "Parsley", "Olives", "Sausages", "Ham", "Salami", "Tuna", "Mussels",
        "Crab", "Noodles", "Lentils", "Oats", "Soy sauce", "Vinegar", "Ketchup", "Mustard", "Mayonnaise",
        "Jam", "Chocolate spread", "Pepper", "Spices", "Cinnamon", "Vanilla", "Baking powder",
        "Tortilla chips", "Jelly", "Spaghetti", "Lasagne sheets", "Couscous", "Bulgur", "Quinoa", "Polenta",
        "Breadcrumbs", "Kidney beans", "White beans", "Black beans", "Coconut milk", "Tomato paste",
        "Passata", "Pesto", "Curry paste", "Fish sauce", "Chilli sauce", "Sesame oil", "Sunflower oil",
        "Balsamic", "Maple syrup", "Brown sugar", "Icing sugar", "Vanilla sugar", "Yeast", "Cornflour",
        "Cocoa powder", "Chocolate chips", "Raisins", "Dates", "Dried apricots", "Almonds", "Walnuts",
        "Cashews", "Pistachios", "Hazelnuts", "Sesame seeds", "Sunflower seeds", "Chia seeds", "Tahini",
        "Stock cubes", "Miso", "Nori sheets", "Gherkins", "Capers", "Sauerkraut", "Sun-dried tomatoes",
        "Bay leaves", "Oregano", "Paprika", "Curry powder", "Turmeric", "Cumin", "Nutmeg", "Cloves",
        "Chilli flakes", "Muesli", "Rice cakes", "Crispbread", "Cake", "Muffins", "Doughnuts", "Pretzels",
        "Pancakes", "Sweets", "Crackers", "Pizza", "Soup", "Burger", "Sushi", "Tacos", "Smoothie",
        "Lemonade", "Sparkling water", "Cocktail",
    ]

    /// Other words people type, and the drawing they get.
    private static let otherNames: [String: String] = [
        "bell pepper": "Peppers", "red pepper": "Peppers", "green pepper": "Peppers",
        "yellow pepper": "Peppers", "black pepper": "Pepper", "prawn": "Shrimp", "mince": "Minced meat",
        "ground beef": "Minced meat", "beef": "Steak", "pork": "Steak", "lettuce": "Salad",
        "rocket": "Salad", "zucchini": "Courgettes", "eggplant": "Aubergines", "blueberries": "Berries",
        "penne": "Pasta", "macaroni": "Pasta", "basil": "Fresh basil", "chilli": "Chillies",
        "chili": "Chillies", "yoghurt": "Yogurt", "peas": "Frozen peas", "oil": "Olive oil",
        "ramen": "Noodles", "fish": "Salmon", "broth": "Stock", "donut": "Doughnuts", "chips": "Crisps",
        "sweetcorn": "Corn", "scallion": "Spring onions", "coriander": "Parsley", "herbs": "Parsley",
        "oatmeal": "Oats", "nutella": "Chocolate spread", "mayo": "Mayonnaise", "crème fraîche": "Cream",
        "tortillas": "Wraps", "espresso": "Coffee", "juice": "Orange juice", "feta": "Mozzarella",
        "beet": "Beetroot", "balsamic vinegar": "Balsamic", "beans": "White beans", "nori": "Nori sheets",
        "seaweed": "Nori sheets", "lasagne": "Lasagne sheets", "lasagna": "Lasagne sheets",
        "tomato sauce": "Passata", "sriracha": "Chilli sauce", "chili sauce": "Chilli sauce",
        "hot sauce": "Chilli sauce", "chilli powder": "Chilli flakes", "chili flakes": "Chilli flakes",
        "cornstarch": "Cornflour", "starch": "Cornflour", "powdered sugar": "Icing sugar",
        "bouillon": "Stock cubes", "stock cube": "Stock cubes", "pickles": "Gherkins",
        "cocoa": "Cocoa powder", "vegetable oil": "Sunflower oil", "rapeseed oil": "Sunflower oil",
        "thyme": "Oregano", "rosemary": "Oregano", "sultanas": "Raisins", "apricots": "Dried apricots",
        "bay leaf": "Bay leaves", "curry": "Curry powder",
    ]
}
