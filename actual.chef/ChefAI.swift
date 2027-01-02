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

    static func plan(from notes: String, level: String, language: String = "en") async throws -> PlanDraft {
        let session = LanguageModelSession(instructions: """
            You are the Sous chef in a cooking app. Turn the Chef's notes into clear, short steps in cooking order. \
            Keep the Chef's own ideas and ingredients. If the notes are short (for example only the dish name), \
            fill in the usual steps for that dish so it can really be cooked, with realistic timer minutes. \
            Cooking level: \(level). \(UnitSystem.current.promptHint) \
            List every grocery the dish needs. Write the title and steps in \(ListenLanguage.name(of: language)).
            """)
        return try await session.respond(to: notes, generating: PlanDraft.self).content
    }

    /// Food in a photo of the user's fridge, pantry or freezer. The user's choice sets the place,
    /// so the model only has to name what it clearly sees.
    /// `usual`: foods the Chef taught Chef for this place, so the model looks out for them.
    static func foods(in image: CGImage, placeName: String, usual: [String] = []) async throws -> [String] {
        var instructions = """
            You look at a photo of someone's \(placeName.lowercased()). List only food and drink you can clearly see \
            and recognise. Never guess what might be hidden behind or inside something. \
            Use short English names like "Milk", "Eggs", "Carrots". Each food once.
            """
        if !usual.isEmpty {
            instructions += " This household often keeps: \(usual.prefix(30).joined(separator: ", ")). "
                + "Look out for these, but still list only what you can really see."
        }
        let session = LanguageModelSession(instructions: instructions)
        let response = try await session.respond(generating: FoodList.self) {
            "List the food you can clearly see in this photo."
            Attachment(image)
        }
        return response.content.items.map(\.name)
    }

    static func playlist(for dish: String, genres: String) async throws -> PlaylistIdea {
        let session = LanguageModelSession(instructions: "You suggest music search phrases. Never name songs.")
        return try await session.respond(to: "Dish: \(dish). Genres I like: \(genres).",
                                         generating: PlaylistIdea.self).content
    }
}

// MARK: - Music brief

@Generable
nonisolated struct MusicBriefDraft {
    @Guide(description: "One or two genres, copied exactly from the list of genres I like", .maximumCount(2))
    var genres: [String]
    @Guide(description: "Mood while preparing", .anyOf(["calm", "lively"]))
    var prep: String
    @Guide(description: "Mood while cooking", .anyOf(["calm", "lively"]))
    var cook: String
    @Guide(description: "Mood while eating", .anyOf(["calm", "lively"]))
    var eat: String
}

extension ChefAI {
    /// Only genres and moods. Songs always come from Apple's store, never from the model.
    static func musicBrief(for dish: String, minutes: Int, genres: [String]) async throws -> MusicBrief {
        let session = LanguageModelSession(instructions: """
            You choose the mood of music for cooking a dish. Pick at most two genres from the list given. \
            Never name songs or artists.
            """)
        let draft = try await session.respond(
            to: "Dish: \(dish). Cooking takes about \(minutes) minutes. Genres I like: \(genres.joined(separator: ", ")).",
            generating: MusicBriefDraft.self).content
        return MusicBrief(genres: draft.genres.filter(genres.contains),
                          prep: Mood(rawValue: draft.prep) ?? .calm,
                          cook: Mood(rawValue: draft.cook) ?? .lively,
                          eat: Mood(rawValue: draft.eat) ?? .calm)
    }
}

// MARK: - Leaflets (Prospekte)

@Generable
nonisolated struct LeafletProduct {
    @Guide(description: "The product name exactly as printed, without price, brand slogan or amount")
    var printed: String
    @Guide(description: "Short English shopping name, like 'Milk', 'Oat milk', 'Pasta', 'Chicken'. Empty if it is not food or drink")
    var english: String
}

@Generable
nonisolated struct LeafletProducts {
    @Guide(description: "Every food or drink product on offer", .maximumCount(40))
    var products: [LeafletProduct]
}

extension ChefAI {
    private static let leafletInstructions = """
        You read German supermarket leaflets (Prospekte). List the products on offer. \
        Copy each product name as printed. Give a short English shopping name for each. \
        Ignore prices, page numbers, slogans, opening hours and non-food.
        """

    /// Reads a leaflet screenshot directly with the on-device model.
    static func leafletProducts(in image: CGImage) async throws -> [LeafletProduct] {
        let session = LanguageModelSession(instructions: leafletInstructions)
        return try await session.respond(generating: LeafletProducts.self) {
            "List the food and drink products on offer in this leaflet."
            Attachment(image)
        }.content.products
    }

    /// Turns leaflet text (read by Vision) into products, a few lines at a time so long pages fit.
    static func leafletProducts(fromLines lines: [String]) async throws -> [LeafletProduct] {
        var all: [LeafletProduct] = []
        for chunk in stride(from: 0, to: lines.count, by: 25).map({ Array(lines[$0..<min($0 + 25, lines.count)]) }) {
            let session = LanguageModelSession(instructions: leafletInstructions)
            let text = chunk.joined(separator: "\n")
            all += try await session.respond(to: "Leaflet text:\n\(text)", generating: LeafletProducts.self).content.products
        }
        return all
    }
}
