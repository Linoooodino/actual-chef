//
//  ChefLogic.swift
//  MyApp
//
//  Plain logic used by the views, kept here so it can be unit tested.
//

import Foundation
import SwiftData

// MARK: - Cooking

enum CookPlan {
    /// Fallback without AI: every non-empty line becomes one step.
    static func fromLines(_ notes: String) -> (title: String, steps: [PlanStep]) {
        let lines = notes.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let title = lines.count == 1 ? lines[0] : "My recipe"
        return (title, lines.map { PlanStep(text: $0) })
    }

    /// Converts the AI draft into stored steps, ignoring negative timer values.
    static func steps(from draft: [StepDraft]) -> [PlanStep] {
        draft.map { PlanStep(text: $0.text, minutes: max(0, $0.minutes), senseQuestion: $0.senseQuestion) }
    }
}

extension Meal {
    /// Builds the journal entry at the end of a cooking session.
    /// `answers` maps a step index to what the cook noticed; empty answers are dropped.
    static func finished(title: String, steps: [PlanStep], stars: Int, feedback: String,
                         answers: [Int: String], date: Date = .now) -> Meal {
        let meal = Meal(title: title, date: date, steps: steps)
        meal.stars = min(max(stars, 0), 5)
        meal.feedback = feedback.trimmingCharacters(in: .whitespacesAndNewlines)
        meal.senseNotes = answers.sorted { $0.key < $1.key }.compactMap { index, answer in
            let text = answer.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, steps.indices.contains(index) else { return nil }
            return SenseNote(question: steps[index].senseQuestion, answer: text)
        }
        return meal
    }
}

// MARK: - Pantry and shopping

enum PantryLogic {
    static let places = ["Fridge", "Shelf", "Freezer"]

    /// Matches what the AI said ("fridge", "FREEZER", "cupboard") to one of our places.
    static func place(matching text: String) -> String {
        places.first { $0.caseInsensitiveCompare(text.trimmingCharacters(in: .whitespaces)) == .orderedSame } ?? "Shelf"
    }

    /// The SF Symbol for a place, for menus.
    static func symbol(for place: String) -> String {
        switch place {
        case "Fridge": "refrigerator"
        case "Freezer": "snowflake"
        default: "cabinet"
        }
    }

    static func icon(for place: String) -> String {
        switch place {
        case "Fridge": "🥛"
        case "Freezer": "🧊"
        default: "🥫"
        }
    }

    /// Moves every ticked-off shopping item into the pantry. Returns how many moved.
    @discardableResult
    static func moveBought(_ items: [ShoppingItem], in context: ModelContext) -> Int {
        let bought = items.filter(\.done)
        for item in bought {
            context.insert(makeItem(name: item.name, place: GroceryCatalog.pantryPlace(for: GroceryCatalog.section(name: item.name, aisle: item.aisle))))
            context.delete(item)
        }
        return bought.count
    }

    /// Scanned foods that aren't in the pantry yet (case-insensitive, no duplicates).
    static func newFoods(_ found: [FoundFood], existing: [String]) -> [FoundFood] {
        var known = Set(existing.map { $0.lowercased() })
        return found.filter { known.insert($0.name.lowercased()).inserted }
    }
}

// MARK: - Music

struct GenreGroup: Identifiable, Hashable {
    let name: String
    let genres: [String]
    var id: String { name }
}

/// Every genre you can pick, in groups. The first ten names are from the first version; keep them exactly,
/// because picks are saved by name.
let genreGroups = [
    GenreGroup(name: "Pop & indie", genres: ["Pop", "Indie", "Indie pop", "Alternative", "Singer-songwriter", "Dream pop"]),
    GenreGroup(name: "Rock", genres: ["Rock", "Classic rock", "Punk", "Metal"]),
    GenreGroup(name: "Soul & funk", genres: ["Soul", "Neo-soul", "R&B", "Funk", "Disco", "Gospel"]),
    GenreGroup(name: "Hip-hop", genres: ["Hip-hop", "Old-school hip-hop", "German rap", "Lo-fi beats"]),
    GenreGroup(name: "Jazz & blues", genres: ["Jazz", "Swing", "Jazz piano", "Bossa nova", "Asian jazz", "Blues"]),
    GenreGroup(name: "Latin", genres: ["Latin", "Salsa", "Cuban son", "Cumbia", "Bachata", "Reggaeton", "Tango",
                                       "Andean folk"]),
    GenreGroup(name: "Electronic", genres: ["Electronic", "House", "Deep house", "Techno", "Synthwave", "Ambient",
                                            "Chillout"]),
    GenreGroup(name: "Africa & Caribbean", genres: ["Afrobeats", "Amapiano", "Highlife", "Reggae", "Dancehall"]),
    GenreGroup(name: "Europe", genres: ["Italian classics", "French chanson", "German pop", "Schlager", "Flamenco"]),
    GenreGroup(name: "Asia", genres: ["City pop", "K-pop", "J-pop", "Bollywood"]),
    GenreGroup(name: "Classical & calm", genres: ["Classical", "Baroque", "Solo piano", "Film scores"]),
    GenreGroup(name: "Country & folk", genres: ["Folk", "Country", "Americana"]),
]

let allGenres = genreGroups.flatMap(\.genres)

/// Your picked genres, saved comma-separated under "genres".
enum GenrePicks {
    static func set(from saved: String) -> Set<String> {
        Set(saved.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
    }

    /// Picks or unpicks one genre. Saved in list order, so the order never jumps around.
    static func toggled(_ genre: String, in saved: String) -> String {
        let picked = set(from: saved).symmetricDifference([genre])
        let known = allGenres.filter(picked.contains)
        let unknown = picked.subtracting(allGenres).sorted()      // keep anything from an older version
        return (known + unknown).joined(separator: ",")
    }

    /// Likes (or unlikes) every genre of one group at once, keeping list order.
    static func settingAll(_ group: GenreGroup, to isOn: Bool, in saved: String) -> String {
        let picked = isOn ? set(from: saved).union(group.genres) : set(from: saved).subtracting(group.genres)
        let known = allGenres.filter(picked.contains)
        let unknown = picked.subtracting(allGenres).sorted()
        return (known + unknown).joined(separator: ",")
    }

    /// "3 of 8 liked" under a group's heading.
    static func likedCount(in group: GenreGroup, saved: String) -> Int {
        let picked = set(from: saved)
        return group.genres.filter(picked.contains).count
    }

    /// Groups with only the genres matching the search (or a whole group if its name matches).
    static func groups(matching search: String) -> [GenreGroup] {
        let text = search.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return genreGroups }
        return genreGroups.compactMap { group in
            if group.name.localizedStandardContains(text) { return group }
            let found = group.genres.filter { $0.localizedStandardContains(text) }
            return found.isEmpty ? nil : GenreGroup(name: group.name, genres: found)
        }
    }
}

enum MusicPlatform: String, CaseIterable, Identifiable {
    case spotify = "Spotify"
    case appleMusic = "Apple Music"
    case youTubeMusic = "YouTube Music"
    var id: String { rawValue }

    /// Search link that opens the platform's app (or website) on that phrase.
    func searchURL(for query: String) -> URL? {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? query
        switch self {
        case .spotify:
            return URL(string: "https://open.spotify.com/search/\(encoded)")
        case .appleMusic:
            var parts = URLComponents(string: "https://music.apple.com/search")
            parts?.queryItems = [URLQueryItem(name: "term", value: query)]
            return parts?.url
        case .youTubeMusic:
            var parts = URLComponents(string: "https://music.youtube.com/search")
            parts?.queryItems = [URLQueryItem(name: "q", value: query)]
            return parts?.url
        }
    }
}

struct PlaylistPhase: Identifiable, Hashable {
    let name: String      // Prep, Cook, Eat
    let symbol: String
    let query: String
    var id: String { name }

    static func phases(from idea: PlaylistIdea) -> [PlaylistPhase] {
        [PlaylistPhase(name: "Prep", symbol: "carrot", query: idea.prep),
         PlaylistPhase(name: "Cook", symbol: "flame", query: idea.cook),
         PlaylistPhase(name: "Eat", symbol: "fork.knife", query: idea.eat)]
    }

    /// Upbeat music for the supermarket, from your first genre.
    static func shopping(genres: String) -> PlaylistPhase {
        let first = genres.split(separator: ",").first.map(String.init) ?? "Feel good"
        return PlaylistPhase(name: "Shopping", symbol: "cart", query: "\(first) upbeat")
    }

    /// Fallback without AI, built from the genres picked in onboarding (comma separated).
    static func fallback(genres: String) -> [PlaylistPhase] {
        let first = genres.split(separator: ",").first.map(String.init) ?? "Feel good"
        return phases(from: PlaylistIdea(prep: "\(first) chill", cook: "\(first) upbeat", eat: "\(first) dinner"))
    }
}

// MARK: - Friends

struct FriendSummary: Identifiable, Hashable {
    let name: String
    let count: Int
    let averageStars: Double
    var id: String { name }

    /// One row per friend, best average first. Names match regardless of case and spaces.
    static func make(from ratings: [FriendRating]) -> [FriendSummary] {
        let groups = Dictionary(grouping: ratings) {
            $0.friend.trimmingCharacters(in: .whitespaces).lowercased()
        }
        return groups.values.compactMap { group in
            guard let first = group.first else { return nil }
            let total = group.reduce(0) { $0 + $1.stars }
            return FriendSummary(name: first.friend.trimmingCharacters(in: .whitespaces),
                                 count: group.count,
                                 averageStars: Double(total) / Double(group.count))
        }
        .sorted { ($0.averageStars, $1.name) > ($1.averageStars, $0.name) }
    }
}

// MARK: - Journal calendar

enum JournalCalendar {
    /// Cells for a month grid: `nil` for the blank cells before the 1st, then the start of every day.
    /// Respects the user's first weekday (Monday in Germany, Sunday in the US).
    static func monthGrid(for month: Date, calendar: Calendar = .current) -> [Date?] {
        guard let interval = calendar.dateInterval(of: .month, for: month),
              let days = calendar.range(of: .day, in: .month, for: month) else { return [] }
        let first = interval.start
        let leading = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        let dates: [Date?] = days.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: first) }
        return Array(repeating: nil, count: leading) + dates
    }

    /// Very short weekday names ("M", "T", …) starting with the user's first weekday.
    static func weekdaySymbols(calendar: Calendar = .current) -> [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let start = calendar.firstWeekday - 1
        return Array(symbols[start...] + symbols[..<start])
    }

    /// Groups items by the day they happen on.
    static func byDay<Item>(_ items: [Item], calendar: Calendar = .current,
                            date: (Item) -> Date) -> [Date: [Item]] {
        Dictionary(grouping: items) { calendar.startOfDay(for: date($0)) }
    }

    /// Default time for a planned meal: 18:00 on that day.
    static func dinnerTime(on day: Date, calendar: Calendar = .current) -> Date {
        calendar.date(bySettingHour: 18, minute: 0, second: 0, of: day) ?? day
    }
}

// MARK: - Splash quotes

/// Lines for the starting screen. Use: chefQuotes.randomElement()
/// Checked against web sources on 31 December 2026; books and episodes were not opened.
struct ChefQuote {
    let text: String
    let chef: String
    var verifyFirst = false   // weak or no original source, check before release
}

let chefQuotes: [ChefQuote] = [
    // Checked out
    .init(text: "Where's the lamb sauce?", chef: "Gordon Ramsay"),                        // Hell's Kitchen, 2006
    .init(text: "You have to fall in love with your work.", chef: "Jiro Ono"),            // Jiro Dreams of Sushi
    .init(text: "Schmeckt nicht, gibt's nicht.", chef: "Tim Mälzer"),                     // VOX show title
    .init(text: "People who love to eat are always the best people.", chef: "Julia Child"), // Foundation-verified
    .init(text: "No one is born a great cook, one learns by doing.", chef: "Julia Child"),  // My Life in France
    .init(text: "Mother Nature is the true artist.", chef: "Marco Pierre White"),         // The Devil in the Kitchen
    .init(text: "Simple doesn't mean easy.", chef: "Marcella Hazan"),
    .init(text: "Question everything.", chef: "Heston Blumenthal"),                       // his motto
    .init(text: "Time is an ingredient.", chef: "Dominique Ansel"),                       // his website
    .init(text: "Food is our common ground, a universal experience.", chef: "James Beard"), // Beard on Food
    .init(text: "Never trust a skinny Italian chef.", chef: "Massimo Bottura"),           // his book title, not searched

    // Corrected wording or name
    .init(text: "You don't have to cook fancy or complicated masterpieces.", chef: "Julia Child"),
    .init(text: "Skills can be taught. Character you either have or you don't have.", chef: "Anthony Bourdain"),
    .init(text: "Cooking is the art of recovery or adjustment or compensation.", chef: "Jacques Pépin"),
    .init(text: "Perfection is lots of little things done well.", chef: "Fernand Point"),
    .init(text: "Good cooking is when things taste of what they are.", chef: "Curnonsky"),

    // Weaker sources
    .init(text: "In cooking you've got to have a what-the-hell attitude.", chef: "Julia Child", verifyFirst: true),
    .init(text: "Your body is not a temple, it's an amusement park.", chef: "Anthony Bourdain", verifyFirst: true),
    .init(text: "Good food is very often, even most often, simple food.", chef: "Anthony Bourdain", verifyFirst: true),
    .init(text: "You, as the cook, must bring soul to the recipe.", chef: "Thomas Keller", verifyFirst: true),
    .init(text: "Good food is the foundation of genuine happiness.", chef: "Auguste Escoffier", verifyFirst: true),
    .init(text: "Stock is everything in cooking, at least in French cooking.", chef: "Auguste Escoffier", verifyFirst: true),
    .init(text: "Butter! Give me butter! Always butter!", chef: "Fernand Point", verifyFirst: true),
    .init(text: "The simpler the food, the harder it is to prepare it well.", chef: "Joël Robuchon", verifyFirst: true)
]

extension ChefQuote {
    /// The quotes the starting screen may show. While developing, all of them;
    /// in a Release (App Store) build, only the checked ones, so an unverified line can't ship by accident.
    static var shown: [ChefQuote] {
        #if DEBUG
        chefQuotes
        #else
        chefQuotes.filter { !$0.verifyFirst }
        #endif
    }
}

// MARK: - Voice

extension CookPlan {
    /// Spoken notes have no line breaks: split on sentences and "then"/"dann" instead.
    static func fromSpeech(_ transcript: String) -> (title: String, steps: [PlanStep]) {
        var text = " " + transcript + " "
        for joiner in [" and then ", " then ", " und dann ", " dann ", " after that ", " danach "] {
            text = text.replacingOccurrences(of: joiner, with: "\n", options: .caseInsensitive)
        }
        let parts = text.split(whereSeparator: { ".!?;\n".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters)) }
            .filter { !$0.isEmpty }
            .map { $0.prefix(1).uppercased() + $0.dropFirst() }
        let plan = fromLines(parts.joined(separator: "\n"))
        return (parts.count > 1 ? "My recipe" : plan.title, plan.steps)
    }
}

/// Hands-free commands while cooking, in English and German.
enum VoiceCommand: Equatable {
    case next, back, repeatStep, startTimer

    /// Looks only at the last few words, so the command must be the most recent thing said.
    static func parse(_ text: String) -> VoiceCommand? {
        let words = text.lowercased()
            .components(separatedBy: CharacterSet.letters.inverted)
            .filter { !$0.isEmpty }
            .suffix(3)
        guard let last = words.last else { return nil }
        let tail = words.joined(separator: " ")
        if ["next", "weiter", "nächster", "continue"].contains(last) { return .next }
        if ["back", "previous", "zurück"].contains(last) { return .back }
        if ["repeat", "again", "nochmal", "wiederholen"].contains(last) { return .repeatStep }
        if tail.hasSuffix("start timer") || tail.hasSuffix("timer starten") || last == "timer" { return .startTimer }
        return nil
    }
}

// MARK: - Grocery catalog

struct GroceryItem: Hashable, Identifiable {
    let name: String
    let emoji: String
    var id: String { name }
}

struct GroceryCategory: Hashable, Identifiable {
    let name: String
    let emoji: String
    let items: [GroceryItem]
    var id: String { name }
}

enum GroceryCatalog {
    static let other = "Other"

    /// Categories in a typical supermarket walking order; the shopping list is sorted the same way.
    static let categories: [GroceryCategory] = [
        GroceryCategory(name: "Fruit & Veg", emoji: "🥦", items: [
            .init(name: "Apples", emoji: "🍎"), .init(name: "Bananas", emoji: "🍌"), .init(name: "Lemons", emoji: "🍋"),
            .init(name: "Tomatoes", emoji: "🍅"), .init(name: "Potatoes", emoji: "🥔"), .init(name: "Onions", emoji: "🧅"),
            .init(name: "Garlic", emoji: "🧄"), .init(name: "Carrots", emoji: "🥕"), .init(name: "Avocado", emoji: "🥑"),
            .init(name: "Salad", emoji: "🥬"), .init(name: "Peppers", emoji: "🫑"), .init(name: "Fresh basil", emoji: "🌿"),
            .init(name: "Mushrooms", emoji: "🍄"), .init(name: "Berries", emoji: "🫐"),
            .init(name: "Pears", emoji: "🍐"), .init(name: "Oranges", emoji: "🍊"), .init(name: "Limes", emoji: "🍋‍🟩"),
            .init(name: "Strawberries", emoji: "🍓"), .init(name: "Cherries", emoji: "🍒"),
            .init(name: "Grapes", emoji: "🍇"), .init(name: "Peaches", emoji: "🍑"), .init(name: "Plums", emoji: "🍑"),
            .init(name: "Pineapple", emoji: "🍍"), .init(name: "Watermelon", emoji: "🍉"),
            .init(name: "Mango", emoji: "🥭"), .init(name: "Kiwis", emoji: "🥝"), .init(name: "Coconut", emoji: "🥥"),
            .init(name: "Raspberries", emoji: "🍓"), .init(name: "Cucumber", emoji: "🥒"),
            .init(name: "Courgettes", emoji: "🥒"), .init(name: "Aubergines", emoji: "🍆"),
            .init(name: "Broccoli", emoji: "🥦"), .init(name: "Cauliflower", emoji: "🥦"),
            .init(name: "Spinach", emoji: "🥬"), .init(name: "Corn", emoji: "🌽"), .init(name: "Beetroot", emoji: "🫜"),
            .init(name: "Pumpkin", emoji: "🎃"), .init(name: "Leeks", emoji: "🥬"),
            .init(name: "Spring onions", emoji: "🧅"), .init(name: "Chillies", emoji: "🌶️"),
            .init(name: "Ginger", emoji: "🫚"), .init(name: "Asparagus", emoji: "🥬"), .init(name: "Radishes", emoji: "🫜"),
            .init(name: "Celery", emoji: "🥬"), .init(name: "Sweet potatoes", emoji: "🍠"),
            .init(name: "Green beans", emoji: "🫛"), .init(name: "Parsley", emoji: "🌿"),
        ]),
        GroceryCategory(name: "Bread & Bakery", emoji: "🥖", items: [
            .init(name: "Bread", emoji: "🍞"), .init(name: "Baguette", emoji: "🥖"), .init(name: "Rolls", emoji: "🥯"),
            .init(name: "Croissants", emoji: "🥐"), .init(name: "Toast", emoji: "🍞"), .init(name: "Wraps", emoji: "🫓"),
            .init(name: "Cake", emoji: "🍰"), .init(name: "Muffins", emoji: "🧁"), .init(name: "Doughnuts", emoji: "🍩"),
            .init(name: "Pretzels", emoji: "🥨"), .init(name: "Pancakes", emoji: "🥞"),
        ]),
        GroceryCategory(name: "Dairy & Eggs", emoji: "🧀", items: [
            .init(name: "Milk", emoji: "🥛"), .init(name: "Eggs", emoji: "🥚"), .init(name: "Butter", emoji: "🧈"),
            .init(name: "Cheese", emoji: "🧀"), .init(name: "Parmesan", emoji: "🧀"), .init(name: "Mozzarella", emoji: "🧀"),
            .init(name: "Yogurt", emoji: "🥣"), .init(name: "Cream", emoji: "🥛"), .init(name: "Oat milk", emoji: "🥛"),
        ]),
        GroceryCategory(name: "Meat & Fish", emoji: "🥩", items: [
            .init(name: "Chicken", emoji: "🍗"), .init(name: "Minced meat", emoji: "🥩"), .init(name: "Steak", emoji: "🥩"),
            .init(name: "Bacon", emoji: "🥓"), .init(name: "Salmon", emoji: "🐟"), .init(name: "Shrimp", emoji: "🦐"),
            .init(name: "Tofu", emoji: "🧊"),
            .init(name: "Sausages", emoji: "🌭"), .init(name: "Ham", emoji: "🍖"), .init(name: "Salami", emoji: "🍖"),
            .init(name: "Mussels", emoji: "🦪"), .init(name: "Crab", emoji: "🦀"),
        ]),
        GroceryCategory(name: "Pantry & Spices", emoji: "🧂", items: [
            .init(name: "Pasta", emoji: "🍝"), .init(name: "Rice", emoji: "🍚"), .init(name: "Flour", emoji: "🌾"),
            .init(name: "Sugar", emoji: "🍬"), .init(name: "Olive oil", emoji: "🫒"), .init(name: "Salt", emoji: "🧂"),
            .init(name: "Chopped tomatoes", emoji: "🥫"), .init(name: "Chickpeas", emoji: "🥫"), .init(name: "Stock", emoji: "🍲"),
            .init(name: "Honey", emoji: "🍯"), .init(name: "Peanut butter", emoji: "🥜"), .init(name: "Cereal", emoji: "🥣"),
            .init(name: "Olives", emoji: "🫒"), .init(name: "Tuna", emoji: "🐟"), .init(name: "Noodles", emoji: "🍜"),
            .init(name: "Lentils", emoji: "🫘"), .init(name: "Oats", emoji: "🌾"), .init(name: "Soy sauce", emoji: "🍶"),
            .init(name: "Vinegar", emoji: "🍶"), .init(name: "Ketchup", emoji: "🍅"), .init(name: "Mustard", emoji: "🌭"),
            .init(name: "Mayonnaise", emoji: "🥚"), .init(name: "Jam", emoji: "🍓"),
            .init(name: "Chocolate spread", emoji: "🍫"), .init(name: "Pepper", emoji: "🧂"),
            .init(name: "Spices", emoji: "🧂"), .init(name: "Cinnamon", emoji: "🟤"), .init(name: "Vanilla", emoji: "🌼"),
            .init(name: "Baking powder", emoji: "🥄"), .init(name: "Spaghetti", emoji: "🍝"),
            .init(name: "Lasagne sheets", emoji: "🍝"), .init(name: "Couscous", emoji: "🍚"),
            .init(name: "Bulgur", emoji: "🌾"), .init(name: "Quinoa", emoji: "🌾"), .init(name: "Polenta", emoji: "🌽"),
            .init(name: "Breadcrumbs", emoji: "🍞"), .init(name: "Kidney beans", emoji: "🫘"),
            .init(name: "White beans", emoji: "🫘"), .init(name: "Black beans", emoji: "🫘"),
            .init(name: "Coconut milk", emoji: "🥥"), .init(name: "Tomato paste", emoji: "🍅"),
            .init(name: "Passata", emoji: "🍅"), .init(name: "Pesto", emoji: "🌿"), .init(name: "Curry paste", emoji: "🍛"),
            .init(name: "Fish sauce", emoji: "🐟"), .init(name: "Chilli sauce", emoji: "🌶️"),
            .init(name: "Sesame oil", emoji: "🫒"), .init(name: "Sunflower oil", emoji: "🌻"),
            .init(name: "Balsamic", emoji: "🍇"), .init(name: "Maple syrup", emoji: "🍁"),
            .init(name: "Brown sugar", emoji: "🍬"), .init(name: "Icing sugar", emoji: "🍬"),
            .init(name: "Vanilla sugar", emoji: "🌼"), .init(name: "Yeast", emoji: "🍞"),
            .init(name: "Cornflour", emoji: "🌽"), .init(name: "Cocoa powder", emoji: "🍫"),
            .init(name: "Chocolate chips", emoji: "🍫"), .init(name: "Raisins", emoji: "🍇"),
            .init(name: "Dates", emoji: "🌴"), .init(name: "Dried apricots", emoji: "🍑"),
            .init(name: "Almonds", emoji: "🌰"), .init(name: "Walnuts", emoji: "🌰"), .init(name: "Cashews", emoji: "🥜"),
            .init(name: "Pistachios", emoji: "🥜"), .init(name: "Hazelnuts", emoji: "🌰"),
            .init(name: "Sesame seeds", emoji: "🌱"), .init(name: "Sunflower seeds", emoji: "🌻"),
            .init(name: "Chia seeds", emoji: "🌱"), .init(name: "Tahini", emoji: "🥜"),
            .init(name: "Stock cubes", emoji: "🍲"), .init(name: "Miso", emoji: "🍜"),
            .init(name: "Nori sheets", emoji: "🍙"), .init(name: "Gherkins", emoji: "🥒"),
            .init(name: "Capers", emoji: "🫛"), .init(name: "Sauerkraut", emoji: "🥬"),
            .init(name: "Sun-dried tomatoes", emoji: "🍅"), .init(name: "Bay leaves", emoji: "🍃"),
            .init(name: "Oregano", emoji: "🌿"), .init(name: "Paprika", emoji: "🌶️"),
            .init(name: "Curry powder", emoji: "🍛"), .init(name: "Turmeric", emoji: "🫚"),
            .init(name: "Cumin", emoji: "🌱"), .init(name: "Nutmeg", emoji: "🌰"), .init(name: "Cloves", emoji: "🌱"),
            .init(name: "Chilli flakes", emoji: "🌶️"), .init(name: "Muesli", emoji: "🥣"),
            .init(name: "Rice cakes", emoji: "🍘"), .init(name: "Crispbread", emoji: "🍞"),
        ]),
        GroceryCategory(name: "Frozen", emoji: "🧊", items: [
            .init(name: "Frozen peas", emoji: "🫛"), .init(name: "Ice cream", emoji: "🍨"), .init(name: "Frozen pizza", emoji: "🍕"),
            .init(name: "Frozen berries", emoji: "🫐"), .init(name: "Fries", emoji: "🍟"),
        ]),
        GroceryCategory(name: "Snacks & Sweets", emoji: "🍫", items: [
            .init(name: "Chocolate", emoji: "🍫"), .init(name: "Crisps", emoji: "🥔"), .init(name: "Cookies", emoji: "🍪"),
            .init(name: "Nuts", emoji: "🥜"), .init(name: "Popcorn", emoji: "🍿"),
            .init(name: "Tortilla chips", emoji: "🌮"), .init(name: "Jelly", emoji: "🍮"),
            .init(name: "Sweets", emoji: "🍬"), .init(name: "Crackers", emoji: "🍘"),
        ]),
        GroceryCategory(name: "Drinks", emoji: "🧃", items: [
            .init(name: "Water", emoji: "💧"), .init(name: "Orange juice", emoji: "🧃"), .init(name: "Coffee", emoji: "☕️"),
            .init(name: "Tea", emoji: "🍵"), .init(name: "Cola", emoji: "🥤"), .init(name: "Wine", emoji: "🍷"),
            .init(name: "Beer", emoji: "🍺"),
            .init(name: "Smoothie", emoji: "🥤"), .init(name: "Lemonade", emoji: "🍋"),
            .init(name: "Sparkling water", emoji: "💧"), .init(name: "Cocktail", emoji: "🍸"),
        ]),
        GroceryCategory(name: "Household", emoji: "🧻", items: [
            .init(name: "Toilet paper", emoji: "🧻"), .init(name: "Kitchen roll", emoji: "🧻"), .init(name: "Dish soap", emoji: "🧼"),
            .init(name: "Bin bags", emoji: "🗑️"), .init(name: "Sponges", emoji: "🧽"), .init(name: "Baking paper", emoji: "📜"),
        ]),
    ]

    static var allItems: [GroceryItem] { categories.flatMap(\.items) }

    /// Category for an item name; unknown items go to "Other" (sorted last).
    static func category(for name: String) -> String {
        let key = name.lowercased()
        return categories.first { $0.items.contains { $0.name.lowercased() == key } }?.name ?? other
    }

    static func emoji(for name: String) -> String {
        let key = name.lowercased()
        if let exact = allItems.first(where: { $0.name.lowercased() == key }) { return exact.emoji }
        // Whole words only (FoodArt.match), so "Unicorn dust" doesn't find "Corn".
        if let food = FoodArt.match(name), let item = allItems.first(where: { $0.name == food }) { return item.emoji }
        return "🛒"
    }

    /// Which section an item on the list shows in: its saved aisle if that's a known
    /// category, otherwise looked up by name (old items still have aisles like "Other").
    static func section(name: String, aisle: String) -> String {
        categories.contains { $0.name == aisle } ? aisle : category(for: name)
    }

    /// Where a bought item goes in the pantry.
    static func pantryPlace(for category: String) -> String {
        switch category {
        case "Frozen": "Freezer"
        case "Fruit & Veg", "Dairy & Eggs", "Meat & Fish": "Fridge"
        default: "Shelf"
        }
    }

    /// Position in the store walk; "Other" and unknown categories come last.
    static func order(of category: String) -> Int {
        categories.firstIndex { $0.name == category } ?? categories.count
    }

    /// Catalog items whose name contains the search text, best matches (prefix) first.
    static func search(_ text: String, limit: Int = 12) -> [GroceryItem] {
        let query = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return [] }
        let matches = allItems.filter { $0.name.lowercased().contains(query) }
        let unique = Dictionary(grouping: matches, by: \.name).compactMap(\.value.first)
        var sorted = unique
            .sorted { ($0.name.lowercased().hasPrefix(query) ? 0 : 1, $0.name) < ($1.name.lowercased().hasPrefix(query) ? 0 : 1, $1.name) }
        // "cherry tomatos" isn't spelled like any food, but its drawing is Tomatoes: suggest that first.
        if let food = FoodArt.match(text), let item = allItems.first(where: { $0.name == food }), !sorted.contains(item) {
            sorted.insert(item, at: 0)
        }
        return Array(sorted.prefix(limit))
    }
}

// MARK: - Shopping suggestions

enum ShoppingSuggestions {
    /// Ideas for the list: ingredients from upcoming planned meals, then pantry food running out.
    /// Skips anything already on the list. Short plan notes (≤ 3 words) count as ingredients.
    static func make(plans: [ProjectPlan], pantry: [PantryItem], onList: [String],
                     now: Date = .now, limit: Int = 8) -> [String] {
        var seen = Set(onList.map { $0.lowercased() })
        var result: [String] = []
        func add(_ name: String) {
            let trimmed = name.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, seen.insert(trimmed.lowercased()).inserted else { return }
            result.append(trimmed)
        }
        let nextWeek = now.addingTimeInterval(7 * 24 * 60 * 60)
        for plan in plans where plan.date >= now && plan.date <= nextWeek {
            for step in plan.steps where step.text.split(separator: " ").count <= 3 { add(step.text) }
        }
        let soon = now.addingTimeInterval(2 * 24 * 60 * 60)
        for item in pantry where (item.bestBy ?? .distantFuture) <= soon { add(item.name) }
        return Array(result.prefix(limit))
    }
}

// MARK: - Amounts ("2× milk", "500 g mince")

enum GroceryInput {
    private static let units = ["g", "kg", "ml", "l", "pack", "packs", "can", "cans", "bottle", "bottles",
                                "stk", "stück", "dose", "dosen", "packung", "flasche", "bund", "bunch",
                                "oz", "lb", "lbs", "qt", "cup", "cups"]

    /// Splits what someone typed into a name and an amount: "2 milk" → ("Milk", "2×"),
    /// "500 g mince" → ("Mince", "500 g"), "eggs x6" → ("Eggs", "6×"), "basil" → ("Basil", "").
    static func parse(_ text: String) -> (name: String, amount: String) {
        var words = text.split(separator: " ").map(String.init)
        var amount = ""
        if let first = words.first, let number = leadingNumber(first) {
            let rest = first.dropFirst(number.count).lowercased()
            if rest == "x" || rest == "×" {                       // "2x milk"
                amount = number + "×"; words.removeFirst()
            } else if units.contains(rest) {                     // "500g mince"
                amount = number + " " + rest; words.removeFirst()
            } else if rest.isEmpty, words.count > 1 {
                words.removeFirst()
                if let unit = words.first?.lowercased(), units.contains(unit), words.count > 1 {
                    amount = number + " " + unit; words.removeFirst()   // "500 g mince"
                } else if let x = words.first?.lowercased(), x == "x" || x == "×", words.count > 1 {
                    amount = number + "×"; words.removeFirst()           // "2 x milk"
                } else {
                    amount = number + "×"                                // "2 milk"
                }
            }
        } else if words.count > 1, let last = words.last?.lowercased(),
                  last.hasPrefix("x") || last.hasPrefix("×"),
                  let number = leadingNumber(String(last.dropFirst())), number.count == last.count - 1 {
            amount = number + "×"; words.removeLast()                    // "eggs x6"
        }
        let name = words.joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return (name.prefix(1).uppercased() + name.dropFirst(), amount)
    }

    private static func leadingNumber(_ word: String) -> String? {
        let digits = word.prefix { $0.isNumber || $0 == "," || $0 == "." }
        guard let first = digits.first, first.isNumber else { return nil }
        return String(digits)
    }
}

// MARK: - Your store's layout

extension GroceryCatalog {
    /// Category names in the user's own walking order. Unknown names are dropped and
    /// categories the user hasn't placed yet keep their default position at the end.
    static func storeOrder(saved: String) -> [String] {
        let names = categories.map(\.name)
        var result = saved.split(separator: "|").map(String.init).filter { names.contains($0) }
        result = result.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
        return result + names.filter { !result.contains($0) }
    }

    /// Position of a category in a custom order; "Other" is always last.
    static func order(of category: String, in storeOrder: [String]) -> Int {
        storeOrder.firstIndex(of: category) ?? storeOrder.count
    }
}

// MARK: - Sending a list to a friend

enum ShoppingListText {
    /// "• 2× Milk" lines that read well in any messenger and can be pasted back into Chef.
    static func make(_ items: [(name: String, amount: String)]) -> String {
        let lines = items.map { "• " + ($0.amount.isEmpty ? "" : $0.amount + " ") + $0.name }
        return (["🛒 Shopping list from Chef"] + lines).joined(separator: "\n")
    }

    /// Reads a pasted list back: one item per line, bullets and headings ignored.
    static func parse(_ text: String) -> [(name: String, amount: String)] {
        text.split(whereSeparator: \.isNewline).compactMap { line in
            var clean = line.trimmingCharacters(in: .whitespaces)
            guard !clean.hasPrefix("🛒") else { return nil }
            clean = String(clean.drop { "•-*–☐ ".contains($0) })
            // The list we send says "2× Milk"; treat "2×" like "2x".
            let item = GroceryInput.parse(clean.replacingOccurrences(of: "×", with: "x"))
            return item.name.isEmpty ? nil : item
        }
    }
}

// MARK: - Ingredients a recipe needs

enum RecipeIngredients {
    /// "Tomatoes" and "tomato", "Eggs" and "egg" count as the same thing.
    static func normalized(_ name: String) -> String {
        let lower = name.lowercased().trimmingCharacters(in: .whitespaces)
        if lower.hasSuffix("oes") { return String(lower.dropLast(2)) }
        if lower.hasSuffix("s") && !lower.hasSuffix("ss") { return String(lower.dropLast()) }
        return lower
    }

    /// Catalog groceries mentioned in free text ("pasta with tomatoes and garlic").
    static func mentioned(in text: String) -> [String] {
        let found = GroceryCatalog.allItems.map(\.name).filter { name in
            // Whole words (plural allowed), so "hamburger" doesn't find Ham and "cornflakes" doesn't find Corn.
            let pattern = "\\b" + NSRegularExpression.escapedPattern(for: normalized(name)) + "(s|es)?\\b"
            return text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
        }
        // "Olive oil" was said, so don't also list plain "Oil".
        let unique = found.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        return unique.filter { short in
            !unique.contains { $0 != short && normalized($0).contains(normalized(short)) }
        }
    }

    /// What still has to be bought: not in the pantry and not already on the list.
    static func missing(_ ingredients: [String], pantry: [String], onList: [String]) -> [String] {
        let have = Set((pantry + onList).map(normalized))
        var seen = Set<String>()
        return ingredients.filter { name in
            let key = normalized(name)
            return !key.isEmpty && !have.contains(key) && seen.insert(key).inserted
        }
    }
}

// MARK: - Supermarket links

enum StoreLinks {
    /// Home pages of German supermarket chains, used when Maps has no website for a store.
    /// Their weekly offers (Prospekt) are one tap away from there.
    static let chains: [(keyword: String, url: String)] = [
        ("rewe", "https://www.rewe.de"), ("edeka", "https://www.edeka.de"), ("lidl", "https://www.lidl.de"),
        ("aldi süd", "https://www.aldi-sued.de"), ("aldi sud", "https://www.aldi-sued.de"),
        ("aldi nord", "https://www.aldi-nord.de"), ("aldi", "https://www.aldi-sued.de"),
        ("kaufland", "https://www.kaufland.de"), ("penny", "https://www.penny.de"),
        ("netto", "https://www.netto-online.de"), ("norma", "https://www.norma-online.de"),
        ("globus", "https://www.globus.de"), ("tegut", "https://www.tegut.com"),
    ]

    /// Maps files some bistros, kiosks and market halls as "food market"; keep real grocery stores.
    static func looksLikeGroceryStore(name: String, isFoodMarket: Bool) -> Bool {
        if homepage(forStoreNamed: name) != nil { return true }
        let lower = name.lowercased()
        let notAStore = ["bistro", "restaurant", "café", "cafe", "imbiss", "bar", "kiosk", "späti",
                         "bäckerei", "wochenmarkt", "markthalle", "bahnhof"]
        let words = Set(lower.split { !$0.isLetter }.map(String.init))
        let excluded = notAStore.contains { words.contains($0) || ($0.count > 5 && lower.contains($0)) }
        return isFoodMarket && !excluded
    }

    static func homepage(forStoreNamed name: String) -> URL? {
        let lower = name.lowercased()
        return chains.first { lower.contains($0.keyword) }.flatMap { URL(string: $0.url) }
    }
}

/// Typical amounts people buy of a food, offered when you add it to the list.
enum CommonAmounts {
    private static let byName: [String: [String]] = [
        "apples": ["1 kg", "4×", "6×"], "bananas": ["3×", "5×", "1 kg"], "lemons": ["1×", "2×", "4×"],
        "tomatoes": ["500 g", "1 kg", "6×"], "potatoes": ["1 kg", "2,5 kg", "5 kg"], "onions": ["2×", "1 kg", "2 kg"],
        "garlic": ["1×", "2×", "3×"], "carrots": ["500 g", "1 kg", "2 kg"], "avocado": ["1×", "2×", "4×"],
        "salad": ["1×", "2×"], "peppers": ["1×", "3×", "500 g"], "fresh basil": ["1×", "2×"],
        "mushrooms": ["250 g", "500 g"], "berries": ["125 g", "250 g", "500 g"],
        "bread": ["1×", "500 g", "1 kg"], "rolls": ["4×", "6×", "10×"], "croissants": ["2×", "4×", "6×"],
        "milk": ["1 l", "2 l", "6 l"], "oat milk": ["1 l", "2 l", "6 l"], "eggs": ["6×", "10×", "12×"],
        "butter": ["250 g", "500 g"], "cheese": ["200 g", "400 g"], "parmesan": ["100 g", "200 g"],
        "mozzarella": ["1×", "2×", "3×"], "yogurt": ["500 g", "1 kg", "4×"], "cream": ["200 ml", "400 ml"],
        "chicken": ["400 g", "600 g", "1 kg"], "minced meat": ["250 g", "500 g", "1 kg"], "steak": ["1×", "2×", "4×"],
        "bacon": ["100 g", "200 g"], "salmon": ["250 g", "500 g"], "shrimp": ["200 g", "400 g"], "tofu": ["200 g", "400 g"],
        "pasta": ["500 g", "1 kg", "2 kg"], "rice": ["500 g", "1 kg", "2 kg"], "flour": ["1 kg", "2 kg"],
        "sugar": ["500 g", "1 kg"], "olive oil": ["500 ml", "750 ml", "1 l"], "chopped tomatoes": ["1×", "2×", "4×"],
        "chickpeas": ["1×", "2×", "3×"],
        "water": ["6 × 1,5 l", "12 × 1 l"], "orange juice": ["1 l", "2 l"], "coffee": ["250 g", "500 g", "1 kg"],
        "cola": ["1,5 l", "6 × 0,33 l"], "wine": ["1×", "2×", "6×"], "beer": ["6×", "12×", "20×"],
        "toilet paper": ["8×", "16×"], "kitchen roll": ["2×", "4×"],
    ]

    /// Up to three amounts for this food; pieces by default for things we don't know.
    static func options(for name: String) -> [String] {
        if let known = byName[name.lowercased()] { return known }
        switch GroceryCatalog.category(for: name) {
        case "Fruit & Veg": return ["1×", "500 g", "1 kg"]
        case "Meat & Fish": return ["250 g", "500 g", "1 kg"]
        case "Drinks": return ["1 l", "2 l", "6×"]
        default: return ["1×", "2×", "3×"]
        }
    }
}

// MARK: - At home (pantry) extras

extension PantryLogic {
    /// Moves food to another place at home (e.g. minced meat into the freezer). A guessed date is worked out
    /// again for the new place, counted from now; a date you entered yourself stays as it is.
    static func move(_ item: PantryItem, to place: String, now: Date = .now) {
        guard item.place != place else { return }
        // Unknown foods show their place's icon; keep that matching. Known foods keep their own.
        if GroceryCatalog.emoji(for: item.name) == "🛒", item.icon == icon(for: item.place) { item.icon = icon(for: place) }
        item.place = place
        if item.bestBy == nil || item.bestByIsGuess {
            item.bestBy = estimatedUseBy(for: item.name, place: place, from: now)
            item.bestByIsGuess = item.bestBy != nil
        }
    }

    /// "Shelf" is stored (so old data keeps working) but shown as "Pantry".
    static func displayName(for place: String) -> String { place == "Shelf" ? "Pantry" : place }

    /// A cautious guess for how long food usually keeps, by food type and place.
    /// Deliberately on the short side, and `nil` when we don't know: it's a reminder, never a safety promise.
    static func estimatedDays(for name: String, place: String) -> Int? {
        let category = GroceryCatalog.category(for: name)
        if category == "Household" { return nil }

        // The list of 750 foods first. A nil from it is meant: salt keeps for years, and some foods
        // shouldn't be frozen, so they get no date.
        if let food = ShelfLife.find(name) { return food.days(in: place) }

        // Foods the list doesn't know: a cautious rule by food type.
        if place == "Freezer" {
            return ["Meat & Fish"].contains(category) ? 60 : 90
        }
        switch (category, place) {
        case ("Meat & Fish", _): return 1
        case ("Dairy & Eggs", _): return 4
        case ("Fruit & Veg", _): return 4
        case ("Bread & Bakery", _): return 2
        case ("Pantry & Spices", "Shelf"), ("Snacks & Sweets", "Shelf"), ("Drinks", "Shelf"): return 90
        case ("Pantry & Spices", "Fridge"), ("Drinks", "Fridge"): return 5       // opened jars, juice
        default: return nil                                                     // unknown food: no guess
        }
    }

    /// The guessed use-by date, counted from `start` (e.g. the day you bought it).
    static func estimatedUseBy(for name: String, place: String, from start: Date = .now) -> Date? {
        estimatedDays(for: name, place: place).flatMap {
            Calendar.current.date(byAdding: .day, value: $0, to: Calendar.current.startOfDay(for: start))
        }
    }

    /// A new pantry item with a matching emoji and, if we can, a cautious estimated date.
    static func makeItem(name: String, place: String, amount: String = "", now: Date = .now) -> PantryItem {
        let emoji = GroceryCatalog.emoji(for: name)
        let item = PantryItem(name: name, icon: emoji == "🛒" ? icon(for: place) : emoji, place: place)
        item.amount = amount
        if let date = estimatedUseBy(for: name, place: place, from: now) {
            item.bestBy = date
            item.bestByIsGuess = true
        }
        return item
    }

    /// Where food you add at home goes: known food goes where it's usually kept (milk → Fridge,
    /// pasta → Pantry), unknown food stays where you are. Everything added on the Freezer tab stays frozen.
    static func place(forNew name: String, chosen: String) -> String {
        guard chosen != "Freezer" else { return chosen }
        let category = GroceryCatalog.category(for: name)
        guard category != GroceryCatalog.other, category != "Household" else { return chosen }
        return GroceryCatalog.pantryPlace(for: category)
    }

    enum Sort: String, CaseIterable { case useFirst = "Use first", name = "A to Z" }

    /// "Use first": soonest date on top, items without a date last; ties and "A to Z" by name.
    static func sorted(_ items: [PantryItem], by sort: Sort) -> [PantryItem] {
        items.sorted { a, b in
            if sort == .useFirst, a.bestBy != b.bestBy {
                switch (a.bestBy, b.bestBy) {
                case let (x?, y?): return x < y
                case (_?, nil): return true
                default: return false
                }
            }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    /// Whether you already have this food at home (same name, ignoring case and spaces).
    static func has(_ name: String, in items: [PantryItem]) -> Bool {
        let key = name.trimmingCharacters(in: .whitespaces).lowercased()
        return items.contains { $0.name.trimmingCharacters(in: .whitespaces).lowercased() == key }
    }
}

extension PantryLogic {
    /// Within two days.
    static func isSoon(_ date: Date, now: Date = .now) -> Bool { date < now.addingTimeInterval(2 * 24 * 60 * 60) }

    /// "4 Jan", or "~ 4 Jan" when it's Chef's guess.
    static func dateText(_ date: Date, guess: Bool) -> String {
        (guess ? "~ " : "") + date.formatted(.dateTime.day().month())
    }

    static func accessibilityText(_ item: PantryItem) -> String {
        let name = item.amount.isEmpty ? item.name : "\(item.amount) \(item.name)"
        guard let date = item.bestBy else { return name }
        let day = date.formatted(.dateTime.day().month(.wide))
        let when = item.bestByIsGuess ? "estimated use by \(day)" : "use by \(day)"
        return "\(name), \(when)" + (isSoon(date) ? ", use soon" : "")
    }
}

// MARK: - Checking scans before adding

/// One food a scan found, as shown in the review list before anything is saved.
struct ScanCandidate: Identifiable, Equatable {
    let id = UUID()
    var name: String
    var place: String
    var bestBy: Date?
    var bestByIsGuess: Bool
    /// Whether it gets added. Things you already have start switched off.
    var include: Bool
    /// You already have food with this name at home.
    var alreadyHave: Bool
    /// Found because the Chef taught Chef this food after an earlier scan.
    var taught = false
}

enum ScanReview {
    /// Turns what a scan found into review rows: cleaned names, one row per food,
    /// cautious estimated dates, and food you already have marked and switched off.
    static func candidates(from found: [(name: String, place: String)], existing: [PantryItem],
                           now: Date = .now, switchedOn: Bool = true) -> [ScanCandidate] {
        var seen = Set<String>()
        return found.compactMap { food in
            let name = clean(food.name)
            guard !name.isEmpty, seen.insert(name.lowercased()).inserted else { return nil }
            let place = PantryLogic.place(matching: food.place)
            let have = PantryLogic.has(name, in: existing)
            let date = PantryLogic.estimatedUseBy(for: name, place: place, from: now)
            return ScanCandidate(name: name, place: place, bestBy: date, bestByIsGuess: date != nil,
                                 include: switchedOn && !have, alreadyHave: have)
        }
    }

    /// "  fresh BASIL " → "Fresh basil"; catalog names keep their usual spelling.
    static func clean(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        if let known = GroceryCatalog.allItems.first(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            return known.name
        }
        guard let first = trimmed.first else { return "" }
        return first.uppercased() + trimmed.dropFirst().lowercased()
    }

    /// Saves the rows that are switched on, never twice and never something you already have.
    @discardableResult
    static func add(_ rows: [ScanCandidate], existing: [PantryItem], in context: ModelContext) -> Int {
        var added = 0
        var names = Set(existing.map { $0.name.lowercased() })
        for row in rows where row.include {
            let name = row.name.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty, names.insert(name.lowercased()).inserted else { continue }
            let item = PantryLogic.makeItem(name: name, place: row.place)
            item.bestBy = row.bestBy
            item.bestByIsGuess = row.bestBy != nil && row.bestByIsGuess
            context.insert(item)
            added += 1
        }
        return added
    }
}
