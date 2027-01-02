//
//  ChefTests.swift
//  ChefTests
//
//  Unit tests for Chef's data and cooking flow.
//

import Foundation
import AVFoundation
import SwiftUI
import SwiftData
import Testing
@testable import MyApp

/// Fresh database in memory, so tests never touch real data.
@MainActor
private func makeContainer() throws -> ModelContainer {
    try ModelContainer(for: Gadget.self, PantryItem.self, ShoppingItem.self,
                       Meal.self, ProjectPlan.self, FriendRating.self, ProjectMessage.self, Suggestion.self, ScanLesson.self,
                       configurations: ModelConfiguration(isStoredInMemoryOnly: true))
}

// MARK: - Cooking flow

@MainActor
@Suite("Cooking flow")
struct CookingFlowTests {

    @Test func eachLineBecomesAStep() {
        let plan = CookPlan.fromLines("Boil water\n\n  Cook pasta  \nDrain")
        #expect(plan.steps.map(\.text) == ["Boil water", "Cook pasta", "Drain"])
        #expect(plan.title == "My recipe")
        #expect(plan.steps.allSatisfy { $0.minutes == 0 && $0.senseQuestion.isEmpty })
    }

    @Test func singleLineIsAlsoTheTitle() {
        let plan = CookPlan.fromLines("Scrambled eggs")
        #expect(plan.title == "Scrambled eggs")
        #expect(plan.steps.count == 1)
    }

    @Test func emptyNotesGiveNoSteps() {
        #expect(CookPlan.fromLines("  \n \n").steps.isEmpty)
    }

    @Test func aiDraftNeverHasNegativeTimers() {
        let steps = CookPlan.steps(from: [
            StepDraft(text: "Fry onion", minutes: -3, senseQuestion: "Soft?"),
            StepDraft(text: "Simmer", minutes: 15, senseQuestion: ""),
        ])
        #expect(steps.map(\.minutes) == [0, 15])
        #expect(steps[0].senseQuestion == "Soft?")
    }

    @Test func finishedMealKeepsRatingAndWhatYouNoticed() {
        let steps = [PlanStep(text: "Fry garlic", minutes: 2, senseQuestion: "Golden?"),
                     PlanStep(text: "Add tomatoes"),
                     PlanStep(text: "Taste", senseQuestion: "Salty enough?")]
        let meal = Meal.finished(title: "Pasta", steps: steps, stars: 4, feedback: "  More garlic \n",
                                 answers: [2: "Needs salt", 0: "Yes", 1: "   "])
        #expect(meal.title == "Pasta")
        #expect(meal.stars == 4)
        #expect(meal.feedback == "More garlic")
        #expect(meal.steps == steps)
        // Sorted by step, blank answers dropped.
        #expect(meal.senseNotes == [SenseNote(question: "Golden?", answer: "Yes"),
                                    SenseNote(question: "Salty enough?", answer: "Needs salt")])
    }

    @Test(arguments: [(-2, 0), (0, 0), (3, 3), (9, 5)])
    func starsStayBetweenZeroAndFive(input: Int, expected: Int) {
        let meal = Meal.finished(title: "Soup", steps: [], stars: input, feedback: "", answers: [:])
        #expect(meal.stars == expected)
    }

    @Test func answersForMissingStepsAreIgnored() {
        let meal = Meal.finished(title: "Soup", steps: [PlanStep(text: "Heat")], stars: 0,
                                 feedback: "", answers: [5: "Ghost answer"])
        #expect(meal.senseNotes.isEmpty)
    }

    @Test func savedMealCanBeReadBack() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let meal = Meal.finished(title: "Curry", steps: [PlanStep(text: "Fry", minutes: 5, senseQuestion: "Brown?")],
                                 stars: 5, feedback: "Great", answers: [0: "Yes"])
        context.insert(meal)
        try context.save()

        let saved = try context.fetch(FetchDescriptor<Meal>())
        #expect(saved.count == 1)
        #expect(saved.first?.steps.first?.minutes == 5)
        #expect(saved.first?.senseNotes.first?.answer == "Yes")
    }
}

// MARK: - Data

@MainActor
@Suite("Data")
struct DataTests {

    @Test func sampleDataFillsEveryList() throws {
        let container = try makeContainer()  // keep alive: the context needs its container
        let context = container.mainContext
        SampleData.insert(into: context)

        #expect(try context.fetchCount(FetchDescriptor<Meal>()) == 3)
        #expect(try context.fetchCount(FetchDescriptor<ProjectPlan>()) == 2)
        #expect(try context.fetchCount(FetchDescriptor<PantryItem>()) == 7)
        #expect(try context.fetchCount(FetchDescriptor<ShoppingItem>()) == 4)
        #expect(try context.fetchCount(FetchDescriptor<FriendRating>()) == 3)
        #expect(try context.fetchCount(FetchDescriptor<ProjectMessage>()) == 2)
    }

    @Test func deletingAMealDeletesItsRatings() throws {
        let container = try makeContainer()  // keep alive: the context needs its container
        let context = container.mainContext
        let meal = Meal(title: "Pasta")
        context.insert(meal)
        meal.ratings = [FriendRating(friend: "Mia", stars: 5)]
        try context.save()

        context.delete(meal)
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<FriendRating>()) == 0)
    }

    @Test func boughtItemsMoveToPantry() throws {
        let container = try makeContainer()  // keep alive: the context needs its container
        let context = container.mainContext
        let items = [ShoppingItem(name: "Milk", done: true),
                     ShoppingItem(name: "Bread"),
                     ShoppingItem(name: "Eggs", done: true)]
        items.forEach(context.insert)

        let moved = PantryLogic.moveBought(items, in: context)
        try context.save()

        #expect(moved == 2)
        let pantry = try context.fetch(FetchDescriptor<PantryItem>(sortBy: [SortDescriptor(\.name)]))
        #expect(pantry.map(\.name) == ["Eggs", "Milk"])
        let left = try context.fetch(FetchDescriptor<ShoppingItem>())
        #expect(left.map(\.name) == ["Bread"])
    }

    @Test(arguments: [("fridge", "Fridge"), (" FREEZER ", "Freezer"), ("Shelf", "Shelf"), ("cupboard", "Shelf")])
    func scannedPlacesMatchOurPlaces(text: String, expected: String) {
        #expect(PantryLogic.place(matching: text) == expected)
    }

    @Test func scanOnlyAddsNewFood() {
        let found = [FoundFood(name: "Milk", place: "Fridge"),
                     FoundFood(name: "carrots", place: "Fridge"),
                     FoundFood(name: "Carrots", place: "Fridge")]
        let new = PantryLogic.newFoods(found, existing: ["milk"])
        #expect(new.map(\.name) == ["carrots"])
    }

    @Test func friendsAreGroupedAndRanked() {
        let ratings = [FriendRating(friend: "Mia", stars: 5),
                       FriendRating(friend: "mia ", stars: 3),
                       FriendRating(friend: "Sam", stars: 5),
                       FriendRating(friend: "Alex", stars: 4)]
        let friends = FriendSummary.make(from: ratings)
        #expect(friends.map(\.name) == ["Sam", "Alex", "Mia"])
        #expect(friends.last?.count == 2)
        #expect(friends.last?.averageStars == 4)
    }

    @Test func friendsWithTheSameAverageAreSortedByName() {
        let friends = FriendSummary.make(from: [FriendRating(friend: "Zoe", stars: 4),
                                                FriendRating(friend: "Ben", stars: 4)])
        #expect(friends.map(\.name) == ["Ben", "Zoe"])
    }
}

// MARK: - Music

@MainActor
@Suite("Music")
struct MusicTests {

    @Test func spotifyLinkSearchesThePhrase() {
        let url = MusicPlatform.spotify.searchURL(for: "jazz dinner")
        #expect(url?.absoluteString == "https://open.spotify.com/search/jazz%20dinner")
    }

    @Test func appleMusicLinkUsesTerm() throws {
        let url = try #require(MusicPlatform.appleMusic.searchURL(for: "pop & soul"))
        let term = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "term" }?.value
        #expect(url.host() == "music.apple.com")
        #expect(term == "pop & soul")
    }

    @Test func fallbackUsesFirstGenre() {
        let phases = PlaylistPhase.fallback(genres: "Jazz,Soul")
        #expect(phases.map(\.name) == ["Prep", "Cook", "Eat"])
        #expect(phases.map(\.query) == ["Jazz chill", "Jazz upbeat", "Jazz dinner"])
    }

    @Test func fallbackWorksWithoutGenres() {
        #expect(PlaylistPhase.fallback(genres: "").first?.query == "Feel good chill")
    }
}

// MARK: - Journal calendar

@MainActor
@Suite("Journal calendar")
struct JournalCalendarTests {
    /// Fixed calendar so the tests don't depend on the Mac's settings.
    private func calendar(firstWeekday: Int) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, in calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    @Test func januaryStartsOnFridayWithMondayFirst() {
        let calendar = calendar(firstWeekday: 2)            // Monday
        let grid = JournalCalendar.monthGrid(for: date(2027, 1, 15, in: calendar), calendar: calendar)
        // 1 January 2027 is a Friday: Mon–Thu are blank.
        #expect(grid.prefix(4).allSatisfy { $0 == nil })
        #expect(grid[4] == date(2027, 1, 1, in: calendar))
        #expect(grid.compactMap { $0 }.count == 31)
        #expect(grid.last == date(2027, 1, 31, in: calendar))
    }

    @Test func sundayFirstShiftsTheGrid() {
        let calendar = calendar(firstWeekday: 1)            // Sunday
        let grid = JournalCalendar.monthGrid(for: date(2027, 1, 1, in: calendar), calendar: calendar)
        #expect(grid.prefix(5).allSatisfy { $0 == nil })
        #expect(grid[5] == date(2027, 1, 1, in: calendar))
    }

    @Test func februaryInALeapYearHas29Days() {
        let calendar = calendar(firstWeekday: 2)
        let grid = JournalCalendar.monthGrid(for: date(2028, 2, 10, in: calendar), calendar: calendar)
        #expect(grid.compactMap { $0 }.count == 29)
    }

    @Test func weekdaysStartWithFirstWeekday() {
        let symbols = JournalCalendar.weekdaySymbols(calendar: calendar(firstWeekday: 2))
        #expect(symbols.count == 7)
        #expect(symbols.first == calendar(firstWeekday: 2).veryShortStandaloneWeekdaySymbols[1])
    }

    @Test func mealsAreGroupedByDay() {
        let calendar = calendar(firstWeekday: 2)
        let morning = date(2026, 12, 31, in: calendar).addingTimeInterval(9 * 3600)
        let evening = date(2026, 12, 31, in: calendar).addingTimeInterval(20 * 3600)
        let nextDay = date(2027, 1, 1, in: calendar).addingTimeInterval(12 * 3600)
        let meals = [Meal(title: "A", date: morning), Meal(title: "B", date: evening), Meal(title: "C", date: nextDay)]
        let byDay = JournalCalendar.byDay(meals, calendar: calendar) { $0.date }
        #expect(byDay[date(2026, 12, 31, in: calendar)]?.count == 2)
        #expect(byDay[date(2027, 1, 1, in: calendar)]?.map(\.title) == ["C"])
    }

    @Test func plannedMealsDefaultToDinner() {
        let calendar = calendar(firstWeekday: 2)
        let dinner = JournalCalendar.dinnerTime(on: date(2027, 1, 2, in: calendar), calendar: calendar)
        #expect(calendar.component(.hour, from: dinner) == 18)
        #expect(calendar.component(.day, from: dinner) == 2)
    }
}

// MARK: - Voice

@Suite("Voice")
struct VoiceTests {
    @Test func spokenNotesSplitIntoSteps() {
        let plan = CookPlan.fromSpeech("boil the pasta then fry the garlic and then add tomatoes. serve with basil")
        #expect(plan.steps.map(\.text) == ["Boil the pasta", "Fry the garlic", "Add tomatoes", "Serve with basil"])
        #expect(plan.title == "My recipe")
    }

    @Test func germanJoinersWork() {
        let plan = CookPlan.fromSpeech("Zwiebeln schneiden und dann anbraten")
        #expect(plan.steps.map(\.text) == ["Zwiebeln schneiden", "Anbraten"])
    }

    @Test func singleSentenceBecomesTitle() {
        let plan = CookPlan.fromSpeech("pancakes for two")
        #expect(plan.title == "Pancakes for two")
        #expect(plan.steps.count == 1)
    }

    @Test func emptySpeechGivesNoSteps() {
        #expect(CookPlan.fromSpeech("  ").steps.isEmpty)
    }

    @Test(arguments: [
        ("okay next", VoiceCommand.next), ("Weiter!", .next),
        ("go back", .back), ("zurück", .back),
        ("say that again", .repeatStep), ("bitte nochmal", .repeatStep),
        ("start timer", .startTimer), ("Timer starten", .startTimer),
    ])
    func commandsAreRecognised(text: String, command: VoiceCommand) {
        #expect(VoiceCommand.parse(text) == command)
    }

    @Test func commandMustBeTheLastThingSaid() {
        #expect(VoiceCommand.parse("next I add the onions and stir them well") == nil)
        #expect(VoiceCommand.parse("") == nil)
    }
}

// MARK: - Shopping

@Suite("Shopping")
struct ShoppingTests {
    @Test func catalogFindsCategoryAndEmoji() {
        #expect(GroceryCatalog.category(for: "tomatoes") == "Fruit & Veg")
        #expect(GroceryCatalog.category(for: "Unicorn steak") == GroceryCatalog.other)
        #expect(GroceryCatalog.emoji(for: "Tomatoes") == "🍅")
        #expect(GroceryCatalog.emoji(for: "Unicorn dust") == "🛒")
    }

    @Test func storeOrderPutsUnknownLast() {
        #expect(GroceryCatalog.order(of: "Fruit & Veg") == 0)
        #expect(GroceryCatalog.order(of: "Fruit & Veg") < GroceryCatalog.order(of: "Household"))
        #expect(GroceryCatalog.order(of: GroceryCatalog.other) == GroceryCatalog.categories.count)
    }

    @Test func searchPrefersPrefixMatchesAndHasNoDuplicates() {
        let results = GroceryCatalog.search("to")
        #expect(results.first?.name.lowercased().hasPrefix("to") == true)
        #expect(Set(results.map(\.name)).count == results.count)
        #expect(GroceryCatalog.search("   ").isEmpty)
    }

    @Test func oldAislesFallBackToCatalog() {
        #expect(GroceryCatalog.section(name: "Tomatoes", aisle: "Other") == "Fruit & Veg")
        #expect(GroceryCatalog.section(name: "Mystery", aisle: "Frozen") == "Frozen")
        #expect(GroceryCatalog.pantryPlace(for: "Frozen") == "Freezer")
        #expect(GroceryCatalog.pantryPlace(for: "Dairy & Eggs") == "Fridge")
        #expect(GroceryCatalog.pantryPlace(for: "Pantry & Spices") == "Shelf")
    }

    @Test func suggestionsComeFromPlansAndPantryButSkipTheList() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let day: TimeInterval = 24 * 60 * 60
        let soonPlan = ProjectPlan(title: "Pizza", date: now + day,
                                   steps: [PlanStep(text: "Dough"), PlanStep(text: "Tomato sauce"),
                                           PlanStep(text: "Bake it for twenty minutes please")])
        let farPlan = ProjectPlan(title: "Later", date: now + 30 * day, steps: [PlanStep(text: "Rice")])
        let milk = PantryItem(name: "Milk", bestBy: now + day)
        let salt = PantryItem(name: "Salt")
        let result = ShoppingSuggestions.make(plans: [soonPlan, farPlan], pantry: [milk, salt],
                                              onList: ["tomato sauce"], now: now)
        #expect(result == ["Dough", "Milk"])
    }
}

// MARK: - Shopping extras

@Suite("Shopping extras") @MainActor
struct ShoppingExtrasTests {
    @Test(arguments: [
        ("2 milk", "Milk", "2×"), ("2x milk", "Milk", "2×"), ("2 x Milk", "Milk", "2×"),
        ("500 g mince", "Mince", "500 g"), ("500g mince", "Mince", "500 g"), ("1,5 l Milch", "Milch", "1,5 l"),
        ("eggs x6", "Eggs", "6×"), ("basil", "Basil", ""), ("7up", "7up", ""), ("2", "2", ""),
    ])
    func amountsAreSplitFromNames(text: String, name: String, amount: String) {
        let parsed = GroceryInput.parse(text)
        #expect(parsed.name == name)
        #expect(parsed.amount == amount)
    }

    @Test func customStoreOrderKeepsEveryCategoryOnce() {
        let order = GroceryCatalog.storeOrder(saved: "Drinks|Bogus|Drinks|Frozen")
        #expect(order.prefix(2) == ["Drinks", "Frozen"])
        #expect(order.count == GroceryCatalog.categories.count)
        #expect(Set(order).count == order.count)
        #expect(GroceryCatalog.order(of: "Drinks", in: order) == 0)
        #expect(GroceryCatalog.order(of: GroceryCatalog.other, in: order) == order.count)
        #expect(GroceryCatalog.storeOrder(saved: "") == GroceryCatalog.categories.map(\.name))
    }

    @Test func sentListCanBePastedBack() {
        let text = ShoppingListText.make([("Milk", "2×"), ("Basil", ""), ("Mince", "500 g")])
        #expect(text.contains("• 2× Milk"))
        let back = ShoppingListText.parse(text)
        #expect(back.map(\.name) == ["Milk", "Basil", "Mince"])
        #expect(back.map(\.amount) == ["2×", "", "500 g"])
    }

    @Test func pastedPlainListWorksToo() {
        let back = ShoppingListText.parse("- apples\n\n* 3 lemons\nbread")
        #expect(back.map(\.name) == ["Apples", "Lemons", "Bread"])
        #expect(back[1].amount == "3×")
    }

    @Test func ingredientsAreSpottedInWhatWasSaid() {
        let found = RecipeIngredients.mentioned(in: "pasta with a tomato and some potatoes")
        #expect(found.contains("Tomatoes"))
        #expect(found.contains("Potatoes"))
        #expect(!found.contains("Bananas"))
    }

    @Test func onlyMissingIngredientsAreOffered() {
        let missing = RecipeIngredients.missing(["Tomatoes", "Garlic", "Eggs", "garlic", "Basil"],
                                                pantry: ["tomato", "Egg"], onList: ["Basil"])
        #expect(missing == ["Garlic"])
    }

    @Test func storeHomepageFromChainName() {
        #expect(StoreLinks.homepage(forStoreNamed: "REWE Markt Müller")?.host() == "www.rewe.de")
        #expect(StoreLinks.homepage(forStoreNamed: "ALDI Nord")?.host() == "www.aldi-nord.de")
        #expect(StoreLinks.homepage(forStoreNamed: "Corner Shop") == nil)
    }

    @Test func buyingAndUndoing() throws {
        let container = try makeContainer()
        let context = container.mainContext
        ShoppingActions.add("Tomatoes", amount: "2×", existing: [], in: context)
        let item = try #require(try context.fetch(FetchDescriptor<ShoppingItem>()).first)
        #expect(item.amount == "2×")
        #expect(item.aisle == "Fruit & Veg")

        let undo = ShoppingActions.buy(item, pantry: [], toPantry: true, in: context)
        #expect(item.done)
        #expect(try context.fetchCount(FetchDescriptor<PantryItem>()) == 1)

        ShoppingActions.revert(undo, in: context)
        #expect(!item.done)
        #expect(try context.fetchCount(FetchDescriptor<PantryItem>()) == 0)

        // Adding it again doesn't make a duplicate.
        ShoppingActions.add("tomatoes", amount: "", existing: [item], in: context)
        #expect(try context.fetchCount(FetchDescriptor<ShoppingItem>()) == 1)
        #expect(item.amount == "2×")
    }

    @Test func householdItemsSkipThePantry() throws {
        let container = try makeContainer()
        let context = container.mainContext
        ShoppingActions.add("Toilet paper", amount: "", existing: [], in: context)
        let item = try #require(try context.fetch(FetchDescriptor<ShoppingItem>()).first)
        let undo = ShoppingActions.buy(item, pantry: [], toPantry: true, in: context)
        #expect(undo.pantryItem == nil)
    }
}

// MARK: - Starting screen

@Suite("Starting screen") @MainActor
struct StartingScreenTests {
    @Test func everyQuoteHasTextAndAChef() {
        #expect(chefQuotes.count == 24)
        for quote in chefQuotes {
            #expect(!quote.text.isEmpty)
            #expect(!quote.chef.isEmpty)
        }
    }

    @Test func checkedQuotesAreAvailableForRelease() {
        #expect(chefQuotes.filter { !$0.verifyFirst }.count == 16)
        #expect(!ChefQuote.shown.isEmpty)
    }

    @Test func quoteStaysAtLeastTwoSeconds() {
        #expect(SplashView.minimumReadTime >= 3.0)
        #expect(SplashView.quoteDelay == 1)
    }
}

@Suite("Supermarket search")
struct SupermarketSearchTests {
    @Test func chainsAlwaysCount() {
        #expect(StoreLinks.looksLikeGroceryStore(name: "REWE City", isFoodMarket: false))
    }

    @Test func bistrosAndMarketsAreDropped() {
        #expect(!StoreLinks.looksLikeGroceryStore(name: "Japan Plaza Bistro", isFoodMarket: true))
        #expect(!StoreLinks.looksLikeGroceryStore(name: "Wochenmarkt Hackescher Markt", isFoodMarket: true))
        #expect(StoreLinks.looksLikeGroceryStore(name: "Asia-Mekong Supermarket", isFoodMarket: true))
        #expect(StoreLinks.looksLikeGroceryStore(name: "Barbaros Market", isFoodMarket: true))   // "bar" only as a whole word
    }
}

@Suite("Amounts to buy")
struct CommonAmountsTests {
    @Test func knownFoodsHaveTypicalAmounts() {
        #expect(CommonAmounts.options(for: "Eggs") == ["6×", "10×", "12×"])
        #expect(CommonAmounts.options(for: "milk").contains("1 l"))
    }

    @Test func unknownFoodsStillGetChoices() {
        #expect(CommonAmounts.options(for: "Unicorn dust") == ["1×", "2×", "3×"])
        #expect(!CommonAmounts.options(for: "Shrimp").isEmpty)
    }

    @Test func typedNumberBecomesPieces() {
        #expect(GroceryInput.parse("3 Apples").amount == "3×")
        #expect(GroceryInput.parse("750g Pasta").amount == "750 g")
    }
}

@Suite("At home")
@MainActor
struct AtHomeTests {
    private let jan1 = Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 15))!

    private func days(_ date: Date?) -> Int? {
        date.flatMap { Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: jan1), to: $0).day }
    }

    @Test func estimatedDatesAreCautiousAndMarked() {
        let milk = PantryLogic.makeItem(name: "Milk", place: "Fridge", now: jan1)
        #expect(days(milk.bestBy) == 7)      // unopened, from the list of 750 foods
        #expect(milk.bestByIsGuess)
        #expect(milk.icon == "🥛")
        // Raw meat in the fridge only gets a day; frozen keeps much longer.
        #expect(PantryLogic.estimatedDays(for: "Minced meat", place: "Fridge") == 1)
        #expect((PantryLogic.estimatedDays(for: "Minced meat", place: "Freezer") ?? 0) > 30)
    }

    @Test func unknownFoodGetsNoGuess() {
        let item = PantryLogic.makeItem(name: "Grandma's jam", place: "Shelf", now: jan1)
        #expect(item.bestBy == nil)
        #expect(!item.bestByIsGuess)
        #expect(PantryLogic.estimatedDays(for: "Toilet paper", place: "Shelf") == nil)
    }

    @Test func movingFoodWorksOutTheGuessAgainButKeepsYourDate() {
        let mince = PantryLogic.makeItem(name: "Minced meat", place: "Fridge", now: jan1)
        PantryLogic.move(mince, to: "Freezer", now: jan1)
        #expect(mince.place == "Freezer")
        #expect(days(mince.bestBy) == 90)
        #expect(mince.bestByIsGuess)

        let milk = PantryLogic.makeItem(name: "Milk", place: "Fridge", now: jan1)
        let yours = Calendar.current.date(byAdding: .day, value: 3, to: jan1)!
        milk.bestBy = yours
        milk.bestByIsGuess = false
        PantryLogic.move(milk, to: "Freezer", now: jan1)
        #expect(milk.bestBy == yours)
        #expect(milk.icon == "🥛")
    }

    @Test func shelfIsShownAsPantry() {
        #expect(PantryLogic.displayName(for: "Shelf") == "Pantry")
        #expect(PantryLogic.displayName(for: "Fridge") == "Fridge")
        #expect(PantryLogic.places.contains("Shelf"))          // stored value unchanged
    }

    @Test func useFirstPutsSoonestOnTopAndUndatedLast() {
        let a = PantryItem(name: "Butter")
        let b = PantryItem(name: "Milk", bestBy: jan1.addingTimeInterval(86_400))
        let c = PantryItem(name: "Eggs", bestBy: jan1.addingTimeInterval(5 * 86_400))
        #expect(PantryLogic.sorted([a, c, b], by: .useFirst).map(\.name) == ["Milk", "Eggs", "Butter"])
        #expect(PantryLogic.sorted([a, c, b], by: .name).map(\.name) == ["Butter", "Eggs", "Milk"])
    }

    @Test func runningLowMakesNoDuplicates() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let bought = ShoppingItem(name: "Milk", done: true)
        context.insert(bought)
        try context.save()

        for _ in 0..<2 {
            let existing = try context.fetch(FetchDescriptor<ShoppingItem>())
            ShoppingActions.add("milk", amount: "", existing: existing, in: context)
        }
        try context.save()
        let list = try context.fetch(FetchDescriptor<ShoppingItem>())
        #expect(list.count == 1)
        #expect(list.first?.done == false)       // the bought one is back on the list
    }
}

@Suite("Checking scans")
@MainActor
struct ScanReviewTests {
    @Test func duplicatesAreMergedAndKnownFoodIsMarked() {
        let rows = ScanReview.candidates(from: [("milk", "fridge"), ("MILK ", "Fridge"), ("eggs", "Fridge"), ("  ", "Shelf")],
                                         existing: [PantryItem(name: "Eggs")])
        #expect(rows.map(\.name) == ["Milk", "Eggs"])
        #expect(rows[0].include && !rows[0].alreadyHave)
        #expect(!rows[1].include && rows[1].alreadyHave)       // already have eggs: off by default
        #expect(rows[0].bestByIsGuess)
    }

    @Test func addingNeverMakesDuplicates() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let eggs = PantryItem(name: "Eggs")
        context.insert(eggs)
        var rows = ScanReview.candidates(from: [("Milk", "Fridge"), ("Eggs", "Fridge")], existing: [eggs])
        rows[1].include = true                                  // even if switched back on
        rows.append(rows[0])                                    // and listed twice
        let added = ScanReview.add(rows, existing: [eggs], in: context)
        try context.save()
        #expect(added == 1)
        let names = try context.fetch(FetchDescriptor<PantryItem>()).map(\.name).sorted()
        #expect(names == ["Eggs", "Milk"])
    }
}

@Suite("Store offers")
@MainActor
struct StoreOfferTests {
    private let monday = Calendar.current.date(from: DateComponents(year: 2027, month: 1, day: 4, hour: 10))!

    private func offer(_ item: String?, chain: String = "REWE", until days: Int = 5) -> StoreOffer {
        StoreOffer(chain: chain, product: item ?? "Test", item: item, validFrom: monday,
                   validUntil: monday.addingTimeInterval(Double(days) * 86_400), source: .manual)
    }

    @Test func chainComesFromTheStoreName() {
        #expect(StoreChain.chain(forStoreNamed: "REWE City Alexanderplatz") == "REWE")
        #expect(StoreChain.chain(forStoreNamed: "ALDI SÜD Filiale") == "Aldi Süd")
        #expect(StoreChain.chain(forStoreNamed: "Aldi") == "Aldi")
        #expect(StoreChain.chain(forStoreNamed: "Brewery Kreuzberg") == nil)        // whole words only
        #expect(StoreChain.chain(forStoreNamed: "Asia Markt") == nil)
    }

    @Test func otherChainsDontCount() {
        let offers = [offer("Milk", chain: "Lidl")]
        #expect(OfferMatching.offer(for: "Milk", chain: "REWE", in: offers, on: monday) == nil)
        #expect(OfferMatching.offer(for: "Milk", chain: "Lidl", in: offers, on: monday) != nil)
        #expect(OfferMatching.offer(for: "Milk", chain: nil, in: offers, on: monday) == nil)
    }

    @Test func expiredOffersDontCount() {
        let offers = [offer("Milk", until: 2)]
        #expect(OfferMatching.offer(for: "Milk", chain: "REWE", in: offers, on: monday.addingTimeInterval(2 * 86_400)) != nil)
        #expect(OfferMatching.offer(for: "Milk", chain: "REWE", in: offers, on: monday.addingTimeInterval(3 * 86_400)) == nil)
        #expect(OfferMatching.offer(for: "Milk", chain: "REWE", in: offers, on: monday.addingTimeInterval(-86_400)) == nil)
    }

    @Test func oatMilkNeverTagsMilk() {
        let offers = [offer("Oat milk")]
        #expect(OfferMatching.offer(for: "Milk", chain: "REWE", in: offers, on: monday) == nil)
        #expect(OfferMatching.offer(for: "oat  milk", chain: "REWE", in: offers, on: monday) != nil)
        #expect(OfferMatching.catalogName(for: "Oat milk") == "Oat milk")
        // Spaghetti is its own food now (with its own drawing), so it no longer counts as Pasta.
        #expect(OfferMatching.catalogName(for: "Spaghetti") == "Spaghetti")
        #expect(OfferMatching.catalogName(for: "Penne") == "Pasta")
        #expect(OfferMatching.catalogName(for: "Milk chocolate") == nil)
    }

    @Test func offersAreSavedAndLoaded() throws {
        let defaults = try #require(UserDefaults(suiteName: "ChefTests.offers"))
        defaults.removePersistentDomain(forName: "ChefTests.offers")
        let store = SavedOffers(defaults: defaults)
        let first = offer("Milk")
        store.add([first, offer("Butter")])
        store.add([first])                                         // the same product again isn't doubled
        let loaded = store.load()
        #expect(loaded.count == 2)
        #expect(loaded.contains(first))
    }

    @Test func validUntilDefaultsToTheComingSaturday() {
        let saturday = OfferDates.comingSaturday(from: monday)
        #expect(Calendar.current.component(.weekday, from: saturday) == 7)
        #expect(Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: monday), to: saturday).day == 5)
        #expect(OfferDates.comingSaturday(from: saturday) == saturday)
    }
}

@Suite("Reading leaflets")
@MainActor
struct LeafletReadingTests {
    @Test func pricesAndAmountsAreNotProducts() {
        #expect(LeafletReader.looksLikeProduct("Barilla Spaghetti No. 5"))
        #expect(LeafletReader.looksLikeProduct("Hähnchen-Brustfilet"))
        #expect(!LeafletReader.looksLikeProduct("1,29 €"))
        #expect(!LeafletReader.looksLikeProduct("500-g-Packung"))
        #expect(!LeafletReader.looksLikeProduct("400 g"))
        #expect(!LeafletReader.looksLikeProduct("1,25-l-Flasche"))
    }

    @Test func leafletsAreReadColumnByColumn() {
        let pieces = [
            TextReader.Piece(text: "Oatly", minX: 0.52, midY: 0.10, height: 0.02),
            TextReader.Piece(text: "Milch", minX: 0.03, midY: 0.10, height: 0.02),
            TextReader.Piece(text: "0,99 €", minX: 0.03, midY: 0.20, height: 0.04),
            TextReader.Piece(text: "1,79 €", minX: 0.52, midY: 0.20, height: 0.04),
        ]
        #expect(TextReader.order(pieces, layout: .columns) == ["Milch", "0,99 €", "Oatly", "1,79 €"])
    }

    @Test func receiptsKeepProductAndPriceOnOneLine() {
        let pieces = [
            TextReader.Piece(text: "1,19 A", minX: 0.80, midY: 0.301, height: 0.02),
            TextReader.Piece(text: "H-MILCH 3,5%", minX: 0.05, midY: 0.300, height: 0.02),
            TextReader.Piece(text: "PFAND 0,25", minX: 0.05, midY: 0.330, height: 0.02),
        ]
        #expect(TextReader.order(pieces, layout: .rows) == ["H-MILCH 3,5% 1,19 A", "PFAND 0,25"])
    }
}

@MainActor
struct ReceiptTests {
    @Test func skipsLinesThatAreNotFood() {
        for line in ["PFAND 0,25", "Leergut -1,50", "Rabatt -0,50", "SUMME EUR 23,45", "Zwischensumme 12,00",
                     "Kartenzahlung", "girocard", "MwSt 7% 1,23", "PAYBACK Punkte 12", "Rückgeld 0,00",
                     "Vielen Dank für Ihren Einkauf", "1,19 A", "--------", "TSE-Signatur 8f3a"] {
            #expect(ReceiptLines.isSkipped(line), "\(line) should be skipped")
        }
    }

    @Test func keepsFoodLines() {
        for line in ["H-MILCH 3,5% 1,19 A", "BIO BANANE 1,49 A", "BARILLA SPAGHETTI 1,99 A", "KAROTTEN 0,99 A"] {
            #expect(!ReceiptLines.isSkipped(line), "\(line) should be kept")
        }
    }

    @Test func removesPriceAndCount() {
        #expect(ReceiptLines.withoutPrice("H-MILCH 3,5% 1,19 A") == "H-MILCH 3,5%")
        #expect(ReceiptLines.withoutPrice("2 x BIO BANANE 2,98 A") == "BIO BANANE")
        #expect(ReceiptLines.productLines(["REWE Markt GmbH", "H-MILCH 3,5% 1,19 A", "PFAND 0,25", "SUMME 1,44"])
                == ["H-MILCH 3,5%"])
    }

    @Test func receiptRowsStartSwitchedOffWithoutAI() {
        let rows = ScanReview.candidates(from: [("H-MILCH 3,5%", "Fridge")], existing: [], switchedOn: false)
        #expect(rows.count == 1)
        #expect(rows.first?.include == false)
    }

    @Test func ticksOffWholeNamesOnly() {
        let milk = ShoppingItem(name: "Milk")
        let bread = ShoppingItem(name: "Bread")
        let bought = ShoppingItem(name: "Eggs", done: true)
        let matched = ReceiptReader.listItems(matching: ["Oat milk", "Bread", "Eggs"], in: [milk, bread, bought])
        #expect(matched.map(\.name) == ["Bread"])
    }
}

@MainActor
struct GenreTests {
    @Test func firstTenGenresKeepTheirNames() {
        for old in ["Pop", "Indie", "Hip-hop", "Jazz", "Soul", "Latin", "Electronic", "Classical", "Rock", "Afrobeats"] {
            #expect(allGenres.contains(old), "\(old) must stay so saved picks still work")
        }
        #expect(Set(allGenres).count == allGenres.count, "no genre twice")
    }

    @Test func picksAreSavedCommaSeparatedInListOrder() {
        var saved = GenrePicks.toggled("Jazz", in: "")
        saved = GenrePicks.toggled("Pop", in: saved)
        #expect(saved == "Pop,Jazz")
        #expect(GenrePicks.toggled("Pop", in: saved) == "Jazz")
        #expect(GenrePicks.toggled("Jazz", in: "Old genre,Jazz") == "Old genre")
    }

    @Test func searchFindsGenresAndGroups() {
        #expect(GenrePicks.groups(matching: "salsa").map(\.genres) == [["Salsa"]])
        #expect(GenrePicks.groups(matching: "latin").first?.genres.count == 8)
        #expect(GenrePicks.groups(matching: "zzz").isEmpty)
        #expect(GenrePicks.groups(matching: " ").count == genreGroups.count)
    }

    @Test func youTubeMusicSearchLink() throws {
        let url = try #require(MusicPlatform.youTubeMusic.searchURL(for: "jazz & soul"))
        #expect(url.absoluteString == "https://music.youtube.com/search?q=jazz%20%26%20soul")
    }
}

@MainActor
struct AtHomeAddingTests {
    @Test func knownFoodGoesWhereItIsUsuallyKept() {
        #expect(PantryLogic.place(forNew: "Milk", chosen: "Shelf") == "Fridge")
        #expect(PantryLogic.place(forNew: "Pasta", chosen: "Fridge") == "Shelf")
    }

    @Test func unknownFoodStaysWhereYouAre() {
        #expect(PantryLogic.place(forNew: "Grandma's jam", chosen: "Shelf") == "Shelf")
    }

    @Test func freezerTabKeepsEverythingFrozen() {
        #expect(PantryLogic.place(forNew: "Milk", chosen: "Freezer") == "Freezer")
    }

    @Test func amountIsKeptAndBoughtAmountMovesHome() {
        let item = PantryLogic.makeItem(name: "Milk", place: "Fridge", amount: "2×")
        #expect(item.amount == "2×")
        #expect(item.icon == GroceryCatalog.emoji(for: "Milk"))
        #expect(PantryLogic.accessibilityText(item).hasPrefix("2× Milk"))
    }
}

@MainActor
struct DishChatTests {
    private let day = Date(timeIntervalSince1970: 1_800_000_000)
    private func at(_ minutes: Double) -> Date { day.addingTimeInterval(minutes * 60) }

    @Test func cookingAPlanKeepsItsChat() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let plan = ProjectPlan(title: "Pizza", date: at(0))
        plan.cookedWith = ["Mia", "Sam"]
        context.insert(plan)
        let question = ProjectMessage(text: "Who brings basil?", date: at(1))
        let answer = ProjectMessage(text: "Me!", author: "Mia", date: at(2))
        context.insert(question); context.insert(answer)
        plan.messages = [question, answer]
        try context.save()

        let meal = DishChat.journal(plan, in: context)
        try context.save()

        #expect(try context.fetch(FetchDescriptor<ProjectPlan>()).isEmpty)
        let messages = try context.fetch(FetchDescriptor<ProjectMessage>())
        #expect(messages.count == 2)
        #expect(messages.allSatisfy { $0.meal === meal && $0.plan == nil })
        #expect(meal.cookedWith == ["Mia", "Sam"])
        #expect(meal.title == "Pizza")
    }

    @Test func deletingADishDeletesItsMessagesButNotOthers() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let pasta = Meal(title: "Pasta"), soup = Meal(title: "Soup")
        context.insert(pasta); context.insert(soup)
        let a = ProjectMessage(text: "More garlic?"), b = ProjectMessage(text: "Too salty")
        context.insert(a); context.insert(b)
        pasta.messages = [a]; soup.messages = [b]
        try context.save()

        context.delete(pasta)
        try context.save()
        #expect(try context.fetch(FetchDescriptor<ProjectMessage>()).map(\.text) == ["Too salty"])
    }

    @Test func oldMealsStartWithNoChat() {
        let meal = Meal(title: "Old meal")
        #expect(meal.cookedWith.isEmpty)
        #expect(meal.messages.isEmpty)
    }

    @Test func secondLineShowsLastThingSaid() {
        let items = [DishChat.Item(author: "", date: at(1), text: "More garlic next time?"),
                     DishChat.Item(author: "Mia", date: at(2), text: "Best pasta", stars: 5)]
        #expect(DishChat.preview(items: items, cookedWith: ["Mia"]) == "Mia: ★ 5 Best pasta")
        #expect(DishChat.preview(items: Array(items.prefix(1)), cookedWith: []) == "You: More garlic next time?")
    }

    @Test func secondLineWithoutMessages() {
        #expect(DishChat.preview(items: [], cookedWith: ["Mia", " sam ", "mia", ""]) == "Cooked with Mia, sam")
        #expect(DishChat.preview(items: [], cookedWith: []) == "Just you")
    }

    @Test func waitingOnlyAfterYouSaidSomething() {
        let friends = ["Mia", "Sam"]
        #expect(DishChat.waitingFor(cookedWith: friends, items: []).isEmpty)

        let asked = [DishChat.Item(author: "", date: at(1), text: "How was it?")]
        #expect(DishChat.waitingFor(cookedWith: friends, items: asked) == ["Mia", "Sam"])

        let miaRated = asked + [DishChat.Item(author: "mia", date: at(2), text: "", stars: 5)]
        #expect(DishChat.waitingFor(cookedWith: friends, items: miaRated) == ["Sam"])

        let askedAgain = miaRated + [DishChat.Item(author: "", date: at(3), text: "Again Friday?")]
        #expect(DishChat.waitingFor(cookedWith: friends, items: askedAgain) == ["Mia", "Sam"])
    }

    @Test func newestActivityFirst() {
        let planned = DishChat.lastActivity(dishDate: at(100), items: [])
        let chatty = DishChat.lastActivity(dishDate: at(0), items: [DishChat.Item(author: "Mia", date: at(200), text: "Hi")])
        let quiet = DishChat.lastActivity(dishDate: at(50), items: [])
        #expect([quiet, planned, chatty].sorted(by: >) == [chatty, planned, quiet])
    }
}

@MainActor
struct DishChatListTests {
    @Test func everyDishOnceNewestFirst() throws {
        let container = try makeContainer()
        let context = container.mainContext
        SampleData.insert(into: context)
        let meals = try context.fetch(FetchDescriptor<Meal>())
        let plans = try context.fetch(FetchDescriptor<ProjectPlan>())
        let rows = DishChat.rows(meals: meals, plans: plans)

        #expect(rows.count == meals.count + plans.count)
        #expect(Set(rows.map(\.id)).count == rows.count)
        #expect(rows.map(\.lastActivity) == rows.map(\.lastActivity).sorted(by: >))
    }

    @Test func searchFindsDishFriendAndMessage() throws {
        let container = try makeContainer()
        let context = container.mainContext
        SampleData.insert(into: context)
        let rows = DishChat.rows(meals: try context.fetch(FetchDescriptor<Meal>()),
                                 plans: try context.fetch(FetchDescriptor<ProjectPlan>()))

        #expect(DishChat.filter(rows, search: "pizza").map(\.title) == ["Homemade Pizza"])
        #expect(DishChat.filter(rows, search: "basil brings").map(\.title) == ["Homemade Pizza"])
        #expect(DishChat.filter(rows, search: "sam").map(\.title).sorted() == ["Chickpea Curry", "Homemade Pizza"])
        #expect(DishChat.filter(rows, search: "  ").count == rows.count)
        #expect(DishChat.filter(rows, search: "lasagne").isEmpty)
    }

    @Test func clearChatKeepsDishAndRatings() throws {
        let container = try makeContainer()
        let context = container.mainContext
        SampleData.insert(into: context)
        let pasta = try #require(try context.fetch(FetchDescriptor<Meal>()).first { $0.title.contains("Pasta") })

        DishChat.clearChat(DishChat.row(for: pasta), in: context)
        try context.save()

        #expect(pasta.messages.isEmpty)
        #expect(pasta.ratings.count == 1)
        #expect(pasta.photo != nil)
        #expect(try context.fetchCount(FetchDescriptor<Meal>()) == 3)
        #expect(try context.fetchCount(FetchDescriptor<ProjectMessage>()) == 1)   // the pizza chat is untouched
    }

    @Test func daysReadLikeMessages() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Berlin"))
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 20)))
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: now) ?? now }

        #expect(DishChat.dayText(day(0), now: now, calendar: calendar) == "Today")
        #expect(DishChat.dayText(day(1), now: now, calendar: calendar) == "Tomorrow")
        #expect(DishChat.dayText(day(-1), now: now, calendar: calendar) == "Yesterday")
        #expect(DishChat.dayText(day(-20), now: now, calendar: calendar) != "Yesterday")
    }
}

// MARK: - Friends stage 3 and 4: writing in a dish's chat

@MainActor
struct DishChatWritingTests {
    private let day = Date(timeIntervalSince1970: 1_800_000_000)
    private func at(_ minutes: Double) -> Date { day.addingTimeInterval(minutes * 60) }

    @Test func notesAreSavedAsMineAndEmptyOnesAreNot() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let meal = Meal(title: "Pasta")
        context.insert(meal)

        #expect(DishChat.saveMine("   ", to: .meal(meal), in: context) == nil)
        DishChat.saveMine(" More salt ", to: .meal(meal), in: context, now: at(1))

        #expect(meal.messages.count == 1)
        #expect(meal.messages[0].text == "More salt")
        #expect(meal.messages[0].isMine)
    }

    @Test func replyWithStarsBecomesTheirRating() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let meal = Meal(title: "Pasta")
        context.insert(meal)

        DishChat.addReply(from: " Mia ", text: "Best ever", stars: 5, to: .meal(meal), in: context, now: at(2))
        try context.save()

        #expect(meal.ratings.count == 1)
        #expect(meal.ratings[0].friend == "Mia")
        #expect(meal.ratings[0].comment == "Best ever")
        #expect(meal.messages.isEmpty)
        #expect(meal.cookedWith == ["Mia"])
    }

    @Test func replyWithoutStarsIsAMessage_andPlansNeverGetStars() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let meal = Meal(title: "Pasta")
        let plan = ProjectPlan(title: "Pizza")
        context.insert(meal); context.insert(plan)
        plan.cookedWith = ["mia"]

        DishChat.addReply(from: "Sam", text: "Yes please", stars: 0, to: .meal(meal), in: context, now: at(1))
        DishChat.addReply(from: "Mia", text: "I bring basil", stars: 4, to: .plan(plan), in: context, now: at(1))

        #expect(meal.messages.map(\.author) == ["Sam"])
        #expect(meal.ratings.isEmpty)
        #expect(plan.messages.map(\.text) == ["I bring basil"])
        #expect(plan.cookedWith == ["mia"])       // already there, not added twice
        #expect(try context.fetch(FetchDescriptor<FriendRating>()).isEmpty)
    }

    @Test func replyNeedsANameAndSomething() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let meal = Meal(title: "Pasta")
        context.insert(meal)

        DishChat.addReply(from: "", text: "Hi", stars: 0, to: .meal(meal), in: context)
        DishChat.addReply(from: "Mia", text: " ", stars: 0, to: .meal(meal), in: context)

        #expect(meal.messages.isEmpty)
        #expect(meal.cookedWith.isEmpty)
    }

    @Test func deleteRemovesOnlyThatBubble() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let meal = Meal(title: "Pasta")
        context.insert(meal)
        DishChat.saveMine("One", to: .meal(meal), in: context, now: at(1))
        DishChat.saveMine("Two", to: .meal(meal), in: context, now: at(2))
        DishChat.addReply(from: "Mia", text: "", stars: 5, to: .meal(meal), in: context, now: at(3))
        try context.save()

        let items = DishChat.Row.Dish.meal(meal).items
        DishChat.delete(items[0], from: .meal(meal), in: context)
        DishChat.delete(items[2], from: .meal(meal), in: context)
        try context.save()

        #expect(meal.messages.map(\.text) == ["Two"])
        #expect(meal.ratings.isEmpty)
        #expect(try context.fetch(FetchDescriptor<Meal>()).count == 1)
    }

    @Test func cookedWithTicksOnAndOff() {
        #expect(DishChat.toggled("Sam", in: ["Mia"]) == ["Mia", "Sam"])
        #expect(DishChat.toggled("mia", in: ["Mia", "Sam"]) == ["Sam"])
        #expect(DishChat.toggled(" Sam ", in: []) == ["Sam"])
    }

    @Test func knownFriendsComeFromEverywhereOnce() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let meal = Meal(title: "Pasta"); meal.cookedWith = ["Mia"]
        let plan = ProjectPlan(title: "Pizza"); plan.cookedWith = ["sam", "MIA"]
        let rating = FriendRating(friend: "Alex", stars: 4)
        context.insert(meal); context.insert(plan); context.insert(rating)

        #expect(DishChat.knownFriends(meals: [meal], plans: [plan], ratings: [rating]) == ["Alex", "Mia", "sam"])
    }

    @Test func messageTextNamesTheDish() {
        #expect(DishChat.messageBody(dish: "Tomato Pasta", text: " More garlic? ") == "Tomato Pasta: More garlic?")
        #expect(DishChat.messageBody(dish: "Tomato Pasta", text: "") == "Tomato Pasta")
    }

    @Test func dayLineAboveTheFirstMessageOfEachDay() {
        let calendar = Calendar(identifier: .gregorian)
        let items = [
            DishChat.Item(author: "", date: at(0), text: "a"),
            DishChat.Item(author: "", date: at(5), text: "b"),
            DishChat.Item(author: "", date: at(60 * 24), text: "c"),
        ]
        #expect(DishChat.startsNewDay(items, at: 0, calendar: calendar))
        #expect(!DishChat.startsNewDay(items, at: 1, calendar: calendar))
        #expect(DishChat.startsNewDay(items, at: 2, calendar: calendar))
        #expect(!DishChat.startsNewDay(items, at: 3, calendar: calendar))
    }

    @Test func plannedDishKeepsWhatYouWroteAfterCooking() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let plan = ProjectPlan(title: "Pizza")
        context.insert(plan)
        DishChat.saveMine("Who brings basil?", to: .plan(plan), in: context, now: at(1))
        DishChat.addReply(from: "Mia", text: "Me!", stars: 0, to: .plan(plan), in: context, now: at(2))

        let meal = DishChat.journal(plan, in: context)
        try context.save()

        #expect(meal.messages.sorted { $0.date < $1.date }.map(\.text) == ["Who brings basil?", "Me!"])
        #expect(meal.cookedWith == ["Mia"])
    }
}

// MARK: - Swiping between tabs

@MainActor
struct TabPagingTests {
    @Test func neighboursStopAtTheEnds() {
        #expect(TabPaging.neighbour(of: .cook, step: 1) == .shop)
        #expect(TabPaging.neighbour(of: .cook, step: -1) == nil)
        #expect(TabPaging.neighbour(of: .friends, step: 1) == nil)
        #expect(TabPaging.neighbour(of: .journal, step: -1) == .shop)
    }

    @Test func screenFollowsTheFingerButOnlyStretchesAtTheEnds() {
        #expect(TabPaging.offset(for: -120, hasNeighbour: true) == -120)
        #expect(TabPaging.offset(for: 100, hasNeighbour: false) == 20)
    }

    @Test func farEnoughOrAFlickChangesTab() {
        #expect(TabPaging.decision(translation: -200, velocity: 0, width: 400) == 1)
        #expect(TabPaging.decision(translation: 200, velocity: 0, width: 400) == -1)
        #expect(TabPaging.decision(translation: -60, velocity: 0, width: 400) == 0)
        #expect(TabPaging.decision(translation: -40, velocity: -1200, width: 400) == 1)
        #expect(TabPaging.decision(translation: -150, velocity: 900, width: 400) == 0)    // flicked back: stays
    }
}

// MARK: - Music mix

@MainActor struct MusicMixTests {
    /// Fake search results: 6 clean 4-minute songs per artist, plus an explicit one and one by a look-alike artist.
    private func fakeSongs(for artists: [CatalogArtist]) -> [String: [Song]] {
        var result: [String: [Song]] = [:]
        var id = 1
        for artist in artists {
            var list: [Song] = []
            for n in 1...6 {
                list.append(Song(id: id, title: "\(artist.name) song \(n)", artist: artist.name, seconds: 240,
                                 explicit: false, storeURL: nil))
                id += 1
            }
            list.append(Song(id: id, title: "Rude", artist: artist.name, seconds: 240, explicit: true, storeURL: nil))
            list.append(Song(id: id + 1, title: "Cover", artist: artist.name + " Tribute Band", seconds: 240,
                             explicit: false, storeURL: nil))
            // The same song twice under another ID (a re-release).
            list.append(Song(id: id + 2, title: "\(artist.name) song 1", artist: artist.name, seconds: 240,
                             explicit: false, storeURL: nil))
            id += 3
            result[artist.name] = list
        }
        return result
    }

    private func makeMix(seed: UInt64 = 7, stepMinutes: Int = 20) -> (mix: [MixSong], phases: [MixPhase],
                                                                    artists: [CatalogArtist], songs: [String: [Song]]) {
        let brief = MusicBrief(genres: ["Jazz", "Swing"])
        let phases = MixRules.phases(for: brief, stepMinutes: stepMinutes)
        let artists = MixRules.artistsToSearch(for: brief, seed: seed)
        let songs = fakeSongs(for: artists)
        return (MixRules.build(phases: phases, artists: artists, songs: songs, seed: seed), phases, artists, songs)
    }

    @Test func keepsAtMostTwoKnownGenres() {
        #expect(MixRules.genres(["Jazz", "Swing", "Pop"]) == ["Jazz", "Swing"])
        #expect(MixRules.genres(["Made up", "Jazz", "Jazz"]) == ["Jazz"])
    }

    @Test func searchesAtMostTenArtistsFromTheGenres() {
        let artists = MixRules.artistsToSearch(for: MusicBrief(genres: ["Jazz", "Swing"]), seed: 1)
        #expect(artists.count <= MixRules.maxArtistsToSearch)
        let known = Set((MusicCatalog.artists(for: "Jazz") + MusicCatalog.artists(for: "Swing")).map(\.name))
        #expect(artists.allSatisfy { known.contains($0.name) })
    }

    @Test func phasesAddThirtyMinutesForEating() {
        let phases = MixRules.phases(for: MusicBrief(genres: ["Jazz"]), stepMinutes: 45)
        let names: [String] = phases.map(\.name)
        let total: Int = phases.map(\.minutes).reduce(0, +)
        #expect(names == ["Prep", "Cook", "Eat"])
        #expect(total == 75)
    }

    @Test func mixFollowsEveryRule() {
        let (mix, _, _, _) = makeMix()
        #expect(!mix.isEmpty)
        #expect(MixRules.isValid(mix))
        #expect(mix.allSatisfy { !$0.song.explicit && !$0.song.artist.hasSuffix("Tribute Band") })
        #expect(Set(mix.map(\.song.id)).count == mix.count)
        #expect(Set(mix.map(\.song.title)).count == mix.count)
        let perArtist = Dictionary(grouping: mix, by: \.song.artist)
        #expect(perArtist.values.allSatisfy { $0.count <= MixRules.maxSongsPerArtist })
        for (a, b) in zip(mix, mix.dropFirst()) { #expect(a.song.artist != b.song.artist) }
        let order = ["Prep", "Cook", "Eat"]
        let indices = mix.compactMap { order.firstIndex(of: $0.phase) }
        #expect(indices == indices.sorted())
    }

    @Test func mixLastsTheStepsPlusEating() {
        let (mix, _, _, _) = makeMix(stepMinutes: 20)
        #expect(MixRules.totalSeconds(mix) >= (20 + 30) * 60)
    }

    @Test func swapKeepsTheRules() {
        let (mix, phases, artists, songs) = makeMix()
        let swapped = MixRules.swap(2, in: mix, phases: phases, artists: artists, songs: songs, seed: 99)
        #expect(MixRules.isValid(swapped))
        #expect(swapped.count == mix.count)
        #expect(swapped[2].song != mix[2].song)
        #expect(swapped[2].phase == mix[2].phase)
    }

    @Test func allowedNeedsTheExactArtist() {
        let artist = CatalogArtist(name: "Miles Davis", mood: .calm)
        let real = Song(id: 1, title: "So What", artist: "Miles Davis", seconds: 560, explicit: false, storeURL: nil)
        let other = Song(id: 2, title: "So What", artist: "Miles Davis Quintet", seconds: 560, explicit: false,
                         storeURL: nil)
        #expect(MixRules.allowed(real, by: artist))
        #expect(!MixRules.allowed(other, by: artist))
    }

    @Test func readsApplesSearchAnswer() throws {
        let json = """
        {"resultCount":3,"results":[
          {"trackId":11,"trackName":"Blue in Green","artistName":"Miles Davis","trackTimeMillis":337000,
           "trackExplicitness":"notExplicit","trackViewUrl":"https://music.apple.com/de/album/x?i=11"},
          {"trackId":12,"trackName":"Loud","artistName":"Someone","trackTimeMillis":200000,
           "trackExplicitness":"explicit"},
          {"collectionName":"No track here"}
        ]}
        """
        let songs = try ITunesSearch.songs(from: Data(json.utf8))
        #expect(songs.count == 2)
        #expect(songs[0] == Song(id: 11, title: "Blue in Green", artist: "Miles Davis", seconds: 337,
                                 explicit: false, storeURL: "https://music.apple.com/de/album/x?i=11"))
        #expect(songs[1].explicit)
    }

    @Test func searchSendsOnlyTheArtist() throws {
        let url = try #require(ITunesSearch.url(for: "Chet Baker"))
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(items.first { $0.name == "term" }?.value == "Chet Baker")
        #expect(items.first { $0.name == "attribute" }?.value == "artistTerm")
        #expect(url.host() == "itunes.apple.com")
    }
}

// MARK: - Colour themes

struct ColourThemeTests {
    private func luminance(_ hex: UInt32) -> Double {
        func channel(_ v: UInt32) -> Double {
            let c = Double(v & 0xFF) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(hex >> 16) + 0.7152 * channel(hex >> 8) + 0.0722 * channel(hex)
    }

    private func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    @Test func goldSplashTextIsReadable() {
        for background: UInt32 in [0xFFFCF6, 0xEAE1D1] {
            #expect(contrast(SplashGold.quoteLight, background) >= 4.5)
            #expect(contrast(SplashGold.authorLight, background) >= 4.5)
        }
        for background: UInt32 in [0x28211B, 0x060403] {
            #expect(contrast(SplashGold.quoteDark, background) >= 4.5)
            #expect(contrast(SplashGold.authorDark, background) >= 4.5)
        }
    }

    @Test func twelveThemesWithUniqueIDsAndNames() {
        #expect(ChefTheme.all.count == 12)
        #expect(Set(ChefTheme.all.map(\.id)).count == 12)
        #expect(Set(ChefTheme.all.map(\.name)).count == 12)
    }

    @Test func unknownThemeFallsBackToKilnEarth() {
        #expect(ChefTheme.with(id: "nope").name == "Kiln earth")
        #expect(ChefTheme.with(id: "J").name == "Cobalt")
    }

    /// Text on buttons and accents on walls stay readable (WCAG 4.5:1) in every theme, light and dark.
    @Test func everyThemeIsReadable() {
        for theme in ChefTheme.all {
            for mode in Mode.allCases {
                let paint = theme.paint(for: mode)
                #expect(contrast(ChefTheme.cream, paint.accent) >= 4.5, "\(theme.name) \(mode) light button")
                #expect(contrast(paint.dark, ChefTheme.brass) >= 4.5, "\(theme.name) \(mode) dark button")
                #expect(contrast(paint.accent, paint.light) >= 4.5, "\(theme.name) \(mode) light accent")
            }
        }
    }

    @Test func appearanceChoices() {
        #expect(ChefAppearance.system.colorScheme == nil)
        #expect(ChefAppearance.light.colorScheme == .light)
        #expect(ChefAppearance.dark.colorScheme == .dark)
    }
}

// MARK: - Genre headings and tab fade

struct GenreHeadingTests {
    @Test func likeAllAddsEveryGenreOfTheGroupOnce() throws {
        let group = try #require(genreGroups.first)
        let saved = GenrePicks.settingAll(group, to: true, in: group.genres[0])
        #expect(GenrePicks.likedCount(in: group, saved: saved) == group.genres.count)
        let items: [String] = saved.split(separator: ",").map(String.init)
        #expect(items.count == Set(items).count)
    }

    @Test func unlikeAllKeepsOtherGroups() throws {
        let first = try #require(genreGroups.first)
        let other = try #require(genreGroups.last)
        let saved = GenrePicks.settingAll(first, to: true, in: other.genres[0])
        let cleared = GenrePicks.settingAll(first, to: false, in: saved)
        #expect(GenrePicks.likedCount(in: first, saved: cleared) == 0)
        #expect(GenrePicks.set(from: cleared) == [other.genres[0]])
    }
}

struct TabFadeTests {
    @Test func contentFadesAsItSlides() {
        #expect(TabPaging.fade(offset: 0, width: 400) == 1)
        #expect(abs(TabPaging.fade(offset: -400, width: 400) - 0.35) < 0.001)
        #expect(TabPaging.fade(offset: 200, width: 400) > TabPaging.fade(offset: 400, width: 400))
        #expect(TabPaging.fade(offset: 900, width: 400) >= 0.35)
    }
}

// MARK: - Voice feedback and app icons

struct VoiceFeedbackTests {
    @Test func loudnessBecomesZeroToOne() {
        #expect(VoiceLevel.normalized(decibels: -160) == 0)
        #expect(VoiceLevel.normalized(decibels: -50) == 0)
        #expect(VoiceLevel.normalized(decibels: 0) == 1)
        #expect(VoiceLevel.normalized(decibels: 10) == 1)
        #expect(VoiceLevel.normalized(decibels: .nan) == 0)
        #expect(VoiceLevel.normalized(decibels: -20) > VoiceLevel.normalized(decibels: -35))
    }

    @Test func chefNamesTheDishAndSteps() {
        #expect(ChefReply.planReady(title: "Risotto", steps: 5) == "Here's Risotto: 5 steps. Tap Start cooking when you're ready.")
        #expect(ChefReply.planReady(title: " ", steps: 1) == "Here's your plan: 1 step.")
    }
}

@MainActor struct AppIconTests {
    @Test func chromeIsTheMainIconAndTheOthersDiffer() {
        #expect(AppIconChoice.chrome.iconName == nil)
        let names: [String] = AppIconChoice.allCases.compactMap(\.iconName)
        #expect(names.count == 3)
        #expect(Set(names).count == 3)
        #expect(AppIconChoice.glaze.title == "Glaze")
    }

    @Test func glazeHasOneIconPerColourTheme() {
        let names: [String] = ChefTheme.all.compactMap { AppIconChoice.glaze.iconName(themeID: $0.id) }
        #expect(Set(names).count == ChefTheme.all.count)
        #expect(AppIconChoice.glaze.iconName(themeID: "J") == "AppIcon-Glaze-J")
        #expect(AppIconChoice.choice(forIconName: "AppIcon-Glaze-R") == .glaze)
        #expect(AppIconChoice.choice(forIconName: "AppIcon-Clay") == .glaze)     // the old name
        #expect(AppIconChoice.choice(forIconName: "AppIcon-Gold") == .gold)
        #expect(AppIconChoice.choice(forIconName: nil) == .chrome)
    }

    @Test func everyPreviewPictureLoads() {
        for choice in AppIconChoice.allCases {
            for theme in ChefTheme.all {
                let name = choice.preview(themeID: theme.id)
                #expect(UIImage(named: name) != nil, "\(name) is missing")
            }
        }
    }

    @Test func goldIconsGetTheGoldHatVideo() {
        #expect(!AppIconChoice.chrome.isGold)
        #expect(AppIconChoice.allCases.filter(\.isGold).count == 3)
        #expect(HatVideo.name(gold: true, dark: true) == "SplashGold-dark")
        #expect(HatVideo.name(gold: false, dark: false) == "SplashChrome-light")
        for gold in [true, false] {
            for dark in [true, false] {
                #expect(HatVideo.url(gold: gold, dark: dark) != nil)
            }
        }
    }
}

struct HumanVoiceTests {
    @Test func robotVoicesAreSkipped() {
        #expect(VoiceRules.isRobotic(identifier: "com.apple.eloquence.en-US.Rocko", isNovelty: false))
        #expect(VoiceRules.isRobotic(identifier: "com.apple.speech.synthesis.voice.Bubbles", isNovelty: true))
        #expect(!VoiceRules.isRobotic(identifier: "com.apple.voice.premium.en-US.Zoe", isNovelty: false))
    }

    @Test func naturalVoicesRankFirst() {
        let personal = VoiceRules.rank(quality: .default, isPersonal: true)
        let premium = VoiceRules.rank(quality: .premium, isPersonal: false)
        let enhanced = VoiceRules.rank(quality: .enhanced, isPersonal: false)
        let standard = VoiceRules.rank(quality: .default, isPersonal: false)
        #expect(personal > premium)
        #expect(premium > enhanced)
        #expect(enhanced > standard)
    }

    @Test func speaksSentenceBySentence() {
        let parts = VoiceRules.sentences("Chop the onion. Then fry it gently! Ready?")
        #expect(parts == ["Chop the onion.", "Then fry it gently!", "Ready?"])
        #expect(VoiceRules.sentences("Timer set for 5 minutes.") == ["Timer set for 5 minutes."])
    }

    @Test func standardVoicesSpeakSlightlySlower() {
        let premium = VoiceRules.rate(rank: 3)
        let standard = VoiceRules.rate(rank: 1)
        #expect(standard < premium)
    }
}

@MainActor struct ListenLanguageTests {
    @Test func automaticPicksYourFirstKnownLanguage() {
        #expect(ListenLanguage.resolve(choice: "", preferred: ["de-DE", "en-GB"]) == "de-DE")
        #expect(ListenLanguage.resolve(choice: "", preferred: ["fr-FR", "en-GB"]) == "en-GB")
        #expect(ListenLanguage.resolve(choice: "", preferred: ["fr-FR"]) == "en-US")
    }

    @Test func chosenLanguageKeepsYourRegion() {
        #expect(ListenLanguage.resolve(choice: "en", preferred: ["de-DE", "en-GB"]) == "en-GB")
        #expect(ListenLanguage.resolve(choice: "de", preferred: ["en-US"]) == "de-DE")
        #expect(ListenLanguage.resolve(choice: "de", preferred: ["de-AT"]) == "de-AT")
    }

    @Test func germanRepliesGetAGermanVoice() {
        #expect(Speaker.detectLanguage("Die Nudeln kochen etwa zehn Minuten in gesalzenem Wasser.") == "de")
        #expect(Speaker.detectLanguage("Cook the pasta for about ten minutes in salted water.") == "en")
    }
}

struct UnitTests {
    @Test func metricStaysAsSaved() {
        #expect(AmountText.display("500 g", in: .metric) == "500 g")
    }

    @Test func imperialConvertsWeightsAndVolumes() {
        #expect(AmountText.display("500 g", in: .imperial) == "1.1 lb")
        #expect(AmountText.display("100 g", in: .imperial) == "3.5 oz")
        #expect(AmountText.display("250 g", in: .imperial) == "8.8 oz")
        #expect(AmountText.display("1 kg", in: .imperial) == "2.2 lb")
        #expect(AmountText.display("2,5 kg", in: .imperial) == "5.5 lb")
        #expect(AmountText.display("200 ml", in: .imperial) == "6.8 fl oz")
        #expect(AmountText.display("1 l", in: .imperial) == "1.1 qt")
    }

    @Test func piecesAndPacksStay() {
        #expect(AmountText.display("2×", in: .imperial) == "2×")
        #expect(AmountText.display("6 × 1,5 l", in: .imperial) == "6 × 1.6 qt")
        #expect(AmountText.display("", in: .imperial) == "")
    }

    @Test func typedImperialAmountsAreUnderstood() {
        #expect(GroceryInput.parse("2 lb potatoes").amount == "2 lb")
        #expect(GroceryInput.parse("8 oz cheese").name == "Cheese")
    }
}

struct DishMusicTests {
    @Test func dishesGetMusicFromWhereTheyComeFrom() {
        #expect(DishMusic.genre(for: "Pad Kra Pao with a fried egg") == "Asian jazz")
        #expect(DishMusic.genre(for: "Ragù alla bolognese") == "Italian classics")
        #expect(DishMusic.genre(for: "A slow beef stew") == "Classical")
        #expect(DishMusic.genre(for: "Chicken tikka masala") == "Bollywood")
        #expect(DishMusic.genre(for: "Something nice") == nil)
    }

    @Test func everyDishGenreHasArtists() {
        for rule in DishMusic.rules {
            #expect(!MusicCatalog.artists(for: rule.genre).isEmpty, "\(rule.genre)")
        }
    }

    @Test func aiGenreMustBeOneChefKnows() {
        #expect(DishMusic.known(" italian classics. ") == "Italian classics")
        #expect(DishMusic.known("Vietnamese lounge") == nil)
    }

    @Test func sousChefSaysWhereTheMusicIs() {
        let english = SousChefLine.music(genre: "Classical", dish: "Stew", language: "en-GB")
        let german = SousChefLine.music(genre: "Classical", dish: "Eintopf", language: "de-DE")
        #expect(english.contains("top right"))
        #expect(german.contains("oben rechts"))
    }
}

@MainActor struct FoodDrawingTests {
    private func hasBothPictures(_ food: String) -> Bool {
        let asset = FoodArt.asset(for: food)
        return UIImage(named: asset) != nil && UIImage(named: asset + "Ink") != nil
    }

    @Test func everyCatalogFoodHasBothPictures() {
        for item in GroceryCatalog.allItems {
            #expect(hasBothPictures(item.name), "\(item.name)")
        }
    }

    @Test func everyDrawingHasBothPictures() {
        #expect(FoodArt.all.count == 203)
        for food in FoodArt.all {
            #expect(hasBothPictures(food), "\(food)")
        }
    }

    @Test func everyAisleDrawingExists() {
        for category in GroceryCatalog.categories {
            if let food = FoodArt.food(forCategory: category.name) {
                #expect(FoodArt.all.contains(food), "\(category.name)")
            }
        }
    }

    @Test func typedNamesFindTheRightDrawing() {
        #expect(FoodArt.match("Apple") == "Apples")
        #expect(FoodArt.match("Cherry tomatoes") == "Tomatoes")
        #expect(FoodArt.match("Tomato soup") == "Soup")
        #expect(FoodArt.match("Black pepper") == "Pepper")
        #expect(FoodArt.match("Red peppers") == "Peppers")
        #expect(FoodArt.match("Coconut milk") == "Coconut milk")
        #expect(FoodArt.match("Unicorn dust") == nil)
    }

    @Test func emojiOnlyForWholeWords() {
        #expect(GroceryCatalog.emoji(for: "Unicorn dust") == "🛒")
        #expect(GroceryCatalog.emoji(for: "Corn") == "🌽")
        #expect(GroceryCatalog.emoji(for: "Cherry tomatoes") == "🍅")
    }

    @Test func newFoodsGoInTheirAisle() {
        #expect(GroceryCatalog.category(for: "Cucumber") == "Fruit & Veg")
        #expect(GroceryCatalog.category(for: "Tahini") == "Pantry & Spices")
    }

    @Test func recipesOnlyFindWholeWords() {
        let found = RecipeIngredients.mentioned(in: "a hamburger with cornflakes and two tomatoes")
        #expect(!found.contains("Ham"))
        #expect(!found.contains("Corn"))
        #expect(found.contains("Tomatoes"))
    }
}

@MainActor struct TypedFoodSuggestionTests {
    @Test func misspelledFoodIsSuggested() {
        let results = GroceryCatalog.search("cherry tomatos").map(\.name)
        #expect(results.first == "Tomatoes")
    }

    @Test func normalSearchStillWorks() {
        let results = GroceryCatalog.search("milk").map(\.name)
        #expect(results.contains("Milk"))
        #expect(results.contains("Oat milk"))
        #expect(Set(results).count == results.count, "no food twice")
    }

    @Test func nonsenseSuggestsNothing() {
        #expect(GroceryCatalog.search("unicorn dust").isEmpty)
    }
}

@MainActor struct ShelfLifeTests {
    @Test func listHas750FoodsWithNoDoubleNames() {
        #expect(ShelfLife.all.count == 750)
        let names = ShelfLife.all.map { $0.name.lowercased() }
        #expect(Set(names).count == names.count)
    }

    @Test func everyShopFoodIsFound() {
        let missing = GroceryCatalog.categories
            .filter { $0.name != "Household" }
            .flatMap(\.items)
            .map(\.name)
            .filter { ShelfLife.find($0) == nil }
        #expect(missing.isEmpty, "Not in the list: \(missing)")
    }

    @Test func fridgeDays() {
        #expect(PantryLogic.estimatedDays(for: "Minced meat", place: "Fridge") == 1)
        #expect(PantryLogic.estimatedDays(for: "organic eggs", place: "Fridge") == 21)
        #expect(PantryLogic.estimatedDays(for: "Cherry tomato", place: "Fridge") == 5)
        #expect(PantryLogic.estimatedDays(for: "Sirloin steak", place: "Fridge") == 3)
        #expect(PantryLogic.estimatedDays(for: "Zucchini", place: "Fridge") == 4)
        #expect(PantryLogic.estimatedDays(for: "Crème fraîche", place: "Fridge") == 21)
    }

    @Test func shelfDays() {
        #expect(PantryLogic.estimatedDays(for: "Canned tuna", place: "Shelf") == 1095)
        #expect(PantryLogic.estimatedDays(for: "Salt", place: "Shelf") == nil)
        #expect(PantryLogic.estimatedDays(for: "Chicken", place: "Shelf") == 1)
    }

    @Test func freezerDays() {
        #expect(PantryLogic.estimatedDays(for: "Minced meat", place: "Freezer") == 90)
    }

    @Test func unknownFoodsFindNothing() {
        #expect(ShelfLife.find("Grandma's jam") == nil)
        #expect(ShelfLife.find("Unicorn dust") == nil)
    }
}

@MainActor struct SuggestionTests {
    @Test func suggestionsAreSavedOnceEach() throws {
        let context = ModelContext(try makeContainer())
        Suggestions.add(kind: Suggestions.missingDrawing, food: "Dragon fruit", in: context)
        Suggestions.add(kind: Suggestions.missingDrawing, food: "dragon fruit", in: context)
        Suggestions.add(kind: Suggestions.other, text: "Dark mode for the timer", in: context)
        let all = try context.fetch(FetchDescriptor<Suggestion>())
        #expect(all.count == 2)
    }

    @Test func onlyFoodsWithoutADrawingAreOffered() {
        let done = [Suggestion(kind: Suggestions.missingDrawing, food: "Dragon fruit")]
        let offered = Suggestions.foodsWithoutDrawing(["Milk", "Dragon fruit", "Yuzu kosho", "yuzu kosho", " "],
                                                      alreadySuggested: done)
        #expect(offered == ["Yuzu kosho"])      // Milk has a drawing, Dragon fruit was suggested already
    }

    @Test func shareTextListsEverySuggestion() {
        let text = Suggestions.shareText([
            Suggestion(kind: Suggestions.missingDrawing, food: "Yuzu kosho"),
            Suggestion(kind: Suggestions.wrongDate, text: "Fridge, 3 Jan", food: "Tofu"),
            Suggestion(kind: Suggestions.other, text: "Bigger timer"),
        ])
        #expect(text.hasPrefix("Suggestions for Chef"))
        #expect(text.contains("Missing drawing: Yuzu kosho"))
        #expect(text.contains("Wrong date: Tofu (Fridge, 3 Jan)"))
        #expect(text.contains("Other: Bigger timer"))
    }
}

@MainActor struct ScanLessonTests {
    @Test func receiptCodeNeverContainsTheText() throws {
        let code = try #require(ScanLessons.code(forLine: "GOUDA JUNG SCHEIB. 2,49 A"))
        #expect(code.count == 64)                              // SHA-256, as hex
        #expect(!code.lowercased().contains("gouda"))
        #expect(!code.lowercased().contains("scheib"))
        // The same product with another price or tax letter gets the same code.
        #expect(ScanLessons.code(forLine: "Gouda jung Scheib 1,99 B") == code)
        #expect(ScanLessons.code(forLine: "2,49") == nil)      // too short to tell apart
    }

    @Test func taughtReceiptLinesAreFoundAgain() throws {
        let code = try #require(ScanLessons.code(forLine: "JA! H-MILCH 3,5% 1,09 A"))
        let found = ScanLessons.taughtFoods(inLines: ["BROT 2,19 A", "ja! H-Milch 3,5%   1,15 A", "SUMME 3,34"],
                                            codes: [code: "Milk"])
        #expect(found == ["Milk"])
    }

    @Test func cutoutIsOnlyTheBoxAndSmall() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let photo = try #require(UIGraphicsImageRenderer(size: CGSize(width: 2000, height: 1500), format: format)
            .image { ctx in UIColor.orange.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 2000, height: 1500)) }.cgImage)
        let cutout = try #require(ScanLessons.crop(photo, to: CGRect(x: 0.1, y: 0.2, width: 0.25, height: 0.3)))
        #expect(cutout.width == 500 && cutout.height == 450)
        let jpeg = try #require(ScanLessons.smallJPEG(cutout))
        let small = try #require(UIImage(data: jpeg))
        #expect(max(small.size.width, small.size.height) <= 320)
    }

    @Test func lessonsKeepNoPhoto() throws {
        let context = ModelContext(try makeContainer())
        context.insert(ScanLesson(kind: ScanLessons.receipt, name: "Milk", place: "Fridge",
                                  lineCode: ScanLessons.code(forLine: "H-MILCH 3,5%") ?? ""))
        let lesson = try #require(try context.fetch(FetchDescriptor<ScanLesson>()).first)
        #expect(lesson.cutout == nil)
        #expect(lesson.featurePrint == nil)
        #expect(!lesson.lineCode.lowercased().contains("milch"))
    }

    @Test func regionsCoverThePhotoInThreeSizes() {
        let regions = ScanLessons.regions(width: 1000, height: 750)
        #expect(regions.count < 120)                           // the same work for every scan
        #expect(regions.allSatisfy { $0.minX >= 0 && $0.minY >= 0 && $0.maxX <= 1.001 && $0.maxY <= 1.001 })
        #expect(Set(regions.map { ($0.width * 1000).rounded() }).count == 3)
    }

    /// Vision's comparing model only runs on a real iPhone; the simulator can't create it.
    nonisolated static var onRealDevice: Bool {
        #if targetEnvironment(simulator)
        false
        #else
        true
        #endif
    }

    @Test(.enabled(if: onRealDevice, "Vision feature prints need a real iPhone"))
    func matchingFindsAFoodYouTaught() async throws {
        func shelf(_ foods: [(String, CGRect)]) -> CGImage? {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return UIGraphicsImageRenderer(size: CGSize(width: 1000, height: 750), format: format).image { ctx in
                UIColor(red: 0.93, green: 0.9, blue: 0.85, alpha: 1).setFill()
                ctx.fill(CGRect(x: 0, y: 0, width: 1000, height: 750))
                for (name, rect) in foods { UIImage(named: name)?.draw(in: rect) }
            }.cgImage
        }
        let first = try #require(shelf([("FoodApples", CGRect(x: 60, y: 80, width: 260, height: 260)),
                                        ("FoodMilk", CGRect(x: 380, y: 60, width: 240, height: 300))]))
        let later = try #require(shelf([("FoodCheese", CGRect(x: 40, y: 420, width: 260, height: 260)),
                                        ("FoodApples", CGRect(x: 600, y: 120, width: 300, height: 300))]))
        let apples = try #require(ScanLessons.crop(first, to: CGRect(x: 0.05, y: 0.09, width: 0.28, height: 0.38)))
        let print = try await ScanLessons.featurePrint(of: apples)
        let found = await ScanLessons.matches(in: later, known: [.init(name: "Apples", print: print)])
        #expect(found == ["Apples"])
    }
}
