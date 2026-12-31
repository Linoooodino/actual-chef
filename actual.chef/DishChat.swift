//
//  DishChat.swift
//  MyApp
//
//  The rules behind the Friends tab's dish chats, as plain functions so they can be tested.
//  Chef never receives messages: anything a friend "says" here was added by you.
//

import Foundation
import SwiftData

enum DishChat {
    /// One line in a chat: a message or a friend's rating, mixed by date.
    struct Item: Hashable {
        var author: String          // "" means you
        var date: Date
        var text: String
        var stars: Int? = nil       // only for ratings

        var isMine: Bool { author.isEmpty }
    }

    static func items(messages: [ProjectMessage], ratings: [FriendRating] = []) -> [Item] {
        let said = messages.map { Item(author: $0.author, date: $0.date, text: $0.text) }
        let rated = ratings.map { Item(author: $0.friend, date: $0.date, text: $0.comment, stars: $0.stars) }
        return (said + rated).sorted { $0.date < $1.date }
    }

    /// When something last happened with this dish, for "newest first". A plan counts from its planned day.
    static func lastActivity(dishDate: Date, items: [Item]) -> Date {
        max(dishDate, items.map(\.date).max() ?? dishDate)
    }

    /// The grey second line in the chat list: the last thing said or rated, otherwise who you cooked with.
    static func preview(items: [Item], cookedWith: [String]) -> String {
        if let last = items.max(by: { $0.date < $1.date }) {
            let who = last.isMine ? "You" : last.author
            let text = last.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if let stars = last.stars {
                return text.isEmpty ? "\(who): ★ \(stars)" : "\(who): ★ \(stars) \(text)"
            }
            return text.isEmpty ? "\(who): Photo" : "\(who): \(text)"
        }
        let friends = clean(cookedWith)
        return friends.isEmpty ? "Just you" : "Cooked with " + friends.joined(separator: ", ")
    }

    /// Friends you're still waiting on: only once you've said something, and only those who
    /// haven't replied or rated since your last message.
    static func waitingFor(cookedWith: [String], items: [Item]) -> [String] {
        guard let mine = items.filter(\.isMine).map(\.date).max() else { return [] }
        return clean(cookedWith).filter { friend in
            !items.contains { !$0.isMine && same($0.author, friend) && $0.date > mine }
        }
    }

    /// "I cooked it": makes the journal entry and moves the chat and friends over BEFORE the plan is deleted,
    /// because deleting a plan deletes its messages.
    @discardableResult
    static func journal(_ plan: ProjectPlan, in context: ModelContext) -> Meal {
        let meal = Meal(title: plan.title, date: plan.date, steps: plan.steps)
        context.insert(meal)
        meal.cookedWith = plan.cookedWith
        let moving = plan.messages
        plan.messages = []
        for message in moving {
            message.plan = nil
            message.meal = meal
        }
        meal.messages = moving
        context.delete(plan)
        return meal
    }

    /// Trimmed, no empty names, each friend once (ignoring capitals).
    static func clean(_ names: [String]) -> [String] {
        var seen: [String] = []
        for name in names.map({ $0.trimmingCharacters(in: .whitespaces) }) where !name.isEmpty {
            if !seen.contains(where: { same($0, name) }) { seen.append(name) }
        }
        return seen
    }

    private static func same(_ a: String, _ b: String) -> Bool {
        a.trimmingCharacters(in: .whitespaces).caseInsensitiveCompare(b.trimmingCharacters(in: .whitespaces)) == .orderedSame
    }

    // MARK: - Chat list

    /// One row in the Dishes list: a journal meal or a planned meal.
    struct Row: Identifiable {
        enum Dish {
            case meal(Meal)
            case plan(ProjectPlan)
        }

        let dish: Dish
        let id: PersistentIdentifier
        let title: String
        let lastActivity: Date
        let preview: String
        /// Friends' average stars, or nil when nobody rated it.
        let friendsAverage: Double?
        /// Dish name, friends and everything said, for search.
        let searchText: String
        let messageCount: Int

        var isPlan: Bool { if case .plan = dish { true } else { false } }
        var photo: Data? { if case .meal(let meal) = dish { meal.photo } else { nil } }
    }

    static func row(for meal: Meal) -> Row {
        let items = items(messages: meal.messages, ratings: meal.ratings)
        let average = meal.ratings.isEmpty ? nil
            : Double(meal.ratings.map(\.stars).reduce(0, +)) / Double(meal.ratings.count)
        return Row(dish: .meal(meal), id: meal.persistentModelID, title: meal.title,
                   lastActivity: lastActivity(dishDate: meal.date, items: items),
                   preview: preview(items: items, cookedWith: meal.cookedWith), friendsAverage: average,
                   searchText: searchText(title: meal.title, cookedWith: meal.cookedWith, items: items),
                   messageCount: meal.messages.count)
    }

    static func row(for plan: ProjectPlan) -> Row {
        let items = items(messages: plan.messages)
        return Row(dish: .plan(plan), id: plan.persistentModelID, title: plan.title,
                   lastActivity: lastActivity(dishDate: plan.date, items: items),
                   preview: preview(items: items, cookedWith: plan.cookedWith), friendsAverage: nil,
                   searchText: searchText(title: plan.title, cookedWith: plan.cookedWith, items: items),
                   messageCount: plan.messages.count)
    }

    /// Every meal and plan once, newest activity first.
    static func rows(meals: [Meal], plans: [ProjectPlan]) -> [Row] {
        (meals.map(row(for:)) + plans.map(row(for:))).sorted { $0.lastActivity > $1.lastActivity }
    }

    /// Rows whose dish, friends or messages contain every word you typed.
    static func filter(_ rows: [Row], search: String) -> [Row] {
        let words = search.split(separator: " ").map(String.init)
        guard !words.isEmpty else { return rows }
        return rows.filter { row in words.allSatisfy { row.searchText.localizedStandardContains($0) } }
    }

    private static func searchText(title: String, cookedWith: [String], items: [Item]) -> String {
        ([title] + cookedWith + items.flatMap { [$0.author, $0.text] }).joined(separator: " ")
    }

    /// "Today", "Tomorrow", "Yesterday", a weekday within the week around today, otherwise "29 Dec".
    static func dayText(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return "Today" }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now),
                                           to: calendar.startOfDay(for: date)).day ?? 0
        if days == 1 { return "Tomorrow" }
        if days == -1 { return "Yesterday" }
        if abs(days) < 7 { return date.formatted(.dateTime.weekday(.abbreviated)) }
        return date.formatted(.dateTime.day().month(.abbreviated))
    }

    /// Deletes only the messages. The dish, its photo and the friends' ratings stay.
    static func clearChat(_ row: Row, in context: ModelContext) {
        switch row.dish {
        case .meal(let meal):
            let messages = meal.messages
            meal.messages = []
            messages.forEach(context.delete)
        case .plan(let plan):
            let messages = plan.messages
            plan.messages = []
            messages.forEach(context.delete)
        }
    }
}

