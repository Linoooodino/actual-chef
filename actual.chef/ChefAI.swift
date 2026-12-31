//
//  Chef AI.swift
//  MyApp
//
//  Created by Lino Kaethner on 27.12.26.
//


import Foundation
import CoreGraphics
import FoundationModels

@Generable
nonisolated struct StepDraft {
    @Guide(description: "One short cooking instruction")
    var text: String
    @Guide(description: "Timer length in minutes, 0 if none")
    var minutes: Int
    @Guide(description: "A question about what to see, hear or smell. Empty if this is not a key step")
    var senseQuestion: String
}

@Generable
nonisolated struct PlanDraft {
    var title: String
    @Guide(description: "Steps in cooking order", .maximumCount(12))
    var steps: [StepDraft]
    @Guide(description: "Groceries needed, short plural shopping names like 'Tomatoes' or 'Garlic', no amounts", .maximumCount(15))
    var ingredients: [String]
}

@Generable
nonisolated struct FoundFood {
    var name: String
    @Guide(description: "Fridge, Shelf or Freezer")
    var place: String
}

@Generable
nonisolated struct FoodList {
    var items: [FoundFood]
}

@Generable
nonisolated struct PlaylistIdea {
    @Guide(description: "Music search phrase for preparing, 2 to 4 words")
    var prep: String
    @Guide(description: "Music search phrase for cooking, 2 to 4 words")
    var cook: String
    @Guide(description: "Music search phrase for eating, 2 to 4 words")
    var eat: String
}

/// All on-device AI in one place. Check `unavailableReason` before calling.
enum ChefAI {
    static var unavailableReason: String? {
        switch SystemLanguageModel.default.availability {
        case .available: nil
        case .unavailable(.deviceNotEligible): "This iPhone does not support Apple Intelligence."
        case .unavailable(.appleIntelligenceNotEnabled): "Turn on Apple Intelligence in Settings."
        case .unavailable(.modelNotReady): "The model is still downloading."
        case .unavailable: "The on-device model is not available."
        }
    }

    static func plan(from notes: String, level: String) async throws -> PlanDraft {
        let session = LanguageModelSession(instructions: """
            You are Chef, a cooking assistant. Turn the cook's notes into short ordered steps. \
            Cooking level: \(level). Do not add ingredients the cook did not mention.
            """)
        return try await session.respond(to: notes, generating: PlanDraft.self).content
    }

    static func foods(in image: CGImage) async throws -> [FoundFood] {
        let session = LanguageModelSession()
        let response = try await session.respond(generating: FoodList.self) {
            "List only the food you can clearly see in this photo."
            Attachment(image)
        }
        return response.content.items
    }

    static func playlist(for dish: String, genres: String) async throws -> PlaylistIdea {
        let session = LanguageModelSession(instructions: "You suggest music search phrases. Never name songs.")
        return try await session.respond(to: "Dish: \(dish). Genres I like: \(genres).",
                                         generating: PlaylistIdea.self).content
    }
}
