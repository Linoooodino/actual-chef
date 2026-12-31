//
//  Models.swift
//  MyApp
//
//  Created by Lino Kaethner on 27.12.26.
//

import Foundation
import SwiftData

nonisolated struct PlanStep: Codable, Hashable, Sendable {
    var text: String
    var minutes: Int = 0
    var senseQuestion: String = ""
}

nonisolated struct SenseNote: Codable, Hashable, Sendable {
    var question: String
    var answer: String
}

@Model final class Gadget {
    var name: String
    init(name: String) { self.name = name }
}

@Model final class PantryItem {
    var name: String
    var icon: String
    var place: String   // Fridge, Shelf, Freezer
    var bestBy: Date?
    /// True when Chef guessed the use-by date (shown with "~"); false when you typed it or it's printed.
    var bestByIsGuess: Bool = false
    /// "2×", "500 g" or empty. Has a default so old data migrates.
    var amount: String = ""
    init(name: String, icon: String = "🥫", place: String = "Fridge", bestBy: Date? = nil) {
        self.name = name; self.icon = icon; self.place = place; self.bestBy = bestBy
    }
}

@Model final class ShoppingItem {
    var name: String
    var aisle: String
    var done: Bool
    /// When it was added or ticked off; sorts "Recently used". Has a default so old data migrates.
    var changedAt: Date = Date.now
    /// "2×", "500 g" or empty. Has a default so old data migrates.
    var amount: String = ""
    init(name: String, aisle: String = "Other", done: Bool = false) {
        self.name = name; self.aisle = aisle; self.done = done
    }
}

@Model final class Meal {
    var title: String
    var date: Date
    var stars: Int
    var feedback: String
    @Attribute(.externalStorage) var photo: Data?
    var steps: [PlanStep]
    var senseNotes: [SenseNote]
    @Relationship(deleteRule: .cascade, inverse: \FriendRating.meal) var ratings: [FriendRating] = []

    init(title: String, date: Date = .now, steps: [PlanStep] = []) {
        self.title = title; self.date = date; self.steps = steps
        stars = 0; feedback = ""; senseNotes = []
    }
}

@Model final class ProjectPlan {
    var title: String
    var date: Date
    var steps: [PlanStep]
    var platform: String
    var playlistQueries: [String]
    var playlistLink: String

    init(title: String, date: Date = .now, steps: [PlanStep] = [], platform: String = "Spotify") {
        self.title = title; self.date = date; self.steps = steps; self.platform = platform
        playlistQueries = []; playlistLink = ""
    }
}

@Model final class FriendRating {
    var friend: String
    var stars: Int
    var comment: String
    var date: Date
    var meal: Meal?

    init(friend: String, stars: Int, comment: String = "", meal: Meal? = nil) {
        self.friend = friend; self.stars = stars; self.comment = comment
        self.meal = meal; date = .now
    }
}
