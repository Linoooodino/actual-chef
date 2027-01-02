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
    /// Friends you cooked or ate it with. Has a default so old data migrates.
    var cookedWith: [String] = []
    /// The chat about this dish. Deleting the meal deletes its messages (not the friends).
    @Relationship(deleteRule: .cascade, inverse: \ProjectMessage.meal) var messages: [ProjectMessage] = []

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
    /// Friends you're cooking it with. Has a default so old data migrates.
    var cookedWith: [String] = []
    /// The chat while planning. Moves to the meal when you cook it (see `DishChat.journal`).
    @Relationship(deleteRule: .cascade, inverse: \ProjectMessage.plan) var messages: [ProjectMessage] = []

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

/// One message in a dish's chat: something you sent or noted, or a friend's reply you added.
/// Chef never receives messages itself; replies are always typed or pasted in by you.
@Model final class ProjectMessage {
    var text: String = ""
    var date: Date = Date.now
    /// Who wrote it. Empty means you.
    var author: String = ""
    @Attribute(.externalStorage) var photo: Data?
    var meal: Meal?
    var plan: ProjectPlan?

    init(text: String, author: String = "", date: Date = .now, photo: Data? = nil) {
        self.text = text; self.author = author; self.date = date; self.photo = photo
    }

    var isMine: Bool { author.isEmpty }
}

/// Something the Chef wants to tell about the app: a missing drawing, a wrong date, a scan that went wrong…
/// Stays on the iPhone; the Chef can share all of them as text. Every field has a default so old data migrates.
@Model final class Suggestion {
    /// One of `Suggestions.kinds`.
    var kind: String = "Other"
    var text: String = ""
    /// The food it's about, if any (e.g. the food that has no drawing).
    var food: String = ""
    var date: Date = Date.now

    init(kind: String, text: String = "", food: String = "", date: Date = .now) {
        self.kind = kind; self.text = text; self.food = food; self.date = date
    }
}

/// Something the Chef taught Chef after a scan. For photos: a small cut-out of the food (only the box the
/// Chef drew, never the whole photo) and its "feature print" for comparing. For receipts: only a scrambled
/// code of the receipt line, never the photo or the text. Every field has a default so old data migrates.
@Model final class ScanLesson {
    /// "photo" or "receipt".
    var kind: String = "photo"
    var name: String = ""
    /// Fridge, Shelf or Freezer.
    var place: String = "Fridge"
    @Attribute(.externalStorage) var cutout: Data?
    /// Vision's description of the cut-out, used to spot the same food in later photos.
    var featurePrint: Data?
    /// Scrambled code of a receipt line (SHA-256); the text itself is never saved.
    var lineCode: String = ""
    var date: Date = Date.now

    init(kind: String, name: String, place: String, cutout: Data? = nil, featurePrint: Data? = nil,
         lineCode: String = "", date: Date = .now) {
        self.kind = kind; self.name = name; self.place = place; self.cutout = cutout
        self.featurePrint = featurePrint; self.lineCode = lineCode; self.date = date
    }
}
