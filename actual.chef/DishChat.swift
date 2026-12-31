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
}
