//
//  SousChef.swift
//  Chef
//
//  The Sous chef: the voice that helps you, the Chef, in the Cook tab. It answers cooking questions,
//  gives feedback on your plan and, once the plan is thought through, picks music that fits the dish.
//  Everything runs on the iPhone with Apple's on-device model.
//

import Foundation
import FoundationModels

/// What the Sous chef makes of what the Chef just said.
@Generable
nonisolated struct SousChefTurn {
    @Guide(description: "question if the Chef asks something; plan if the Chef describes a dish they want to cook or how they will make it; chat for anything else",
           .anyOf(["question", "plan", "chat"]))
    var kind: String
    @Guide(description: "What the Sous chef says out loud. Warm, specific and useful, one to three short sentences. For a question, the real answer. For a plan, one or two concrete tips or what is still missing.")
    var reply: String
    @Guide(description: "True only if the Chef has said which dish and roughly how they will make it, enough to cook from")
    var planIsThoughtOut: Bool
    @Guide(description: "Short name of the dish being talked about, empty if none")
    var dish: String
}

/// Keeps one conversation, so follow-up questions ("and how long?") make sense.
@MainActor @Observable
final class SousChef {
    private var session: LanguageModelSession?
    private var sessionLanguage = ""

    /// Starts a fresh conversation, e.g. when the Chef clears the plan.
    func reset() { session = nil }

    /// nil when the on-device model isn't available or couldn't answer.
    func respond(to said: String, chefName: String, level: String, pantry: [String],
                 gadgets: [String], language: String) async -> SousChefTurn? {
        guard ChefAI.unavailableReason == nil else { return nil }
        if session == nil || sessionLanguage != language {
            session = LanguageModelSession(instructions: Self.instructions(
                chefName: chefName, level: level, pantry: pantry, gadgets: gadgets, language: language))
            sessionLanguage = language
        }
        do {
            return try await session?.respond(to: said, generating: SousChefTurn.self).content
        } catch {
            // A long conversation can overflow the model's memory: start over once with just this sentence.
            print("Sous chef failed, starting over:", error)
            session = LanguageModelSession(instructions: Self.instructions(
                chefName: chefName, level: level, pantry: pantry, gadgets: gadgets, language: language))
            return try? await session?.respond(to: said, generating: SousChefTurn.self).content
        }
    }

    static func instructions(chefName: String, level: String, pantry: [String], gadgets: [String],
                             language: String) -> String {
        let name = chefName.isEmpty ? "Chef" : "Chef \(chefName)"
        var text = """
            You are the Sous chef in a cooking app. The person talking to you is the Chef, called \(name). \
            Their cooking level: \(level). You help like a friendly, experienced sous chef in a real kitchen: \
            answer questions with concrete facts (temperatures, times, amounts, substitutes), \
            and when the Chef describes a plan, react to it with one or two helpful tips or mention an important \
            step that is missing. Keep it short because it is spoken aloud. Never make up facts you are unsure of. \
            \(UnitSystem.current.promptHint) \
            Always reply in \(ListenLanguage.name(of: language)).
            """
        if !pantry.isEmpty { text += " Food the Chef has at home: \(pantry.prefix(25).joined(separator: ", "))." }
        if !gadgets.isEmpty { text += " Kitchen gadgets: \(gadgets.prefix(15).joined(separator: ", "))." }
        return text
    }
}

// MARK: - Music that fits the dish

/// The genre that fits a dish and where it comes from, e.g. ragù → Italian classics.
/// Plain rules first (so the same dish always gets the same style), the AI only for dishes not listed.
enum DishMusic {
    static let rules: [(words: [String], genre: String)] = [
        (["pad kra pao", "kra pao", "krapow", "pad thai", "thai", "pho", "phở", "vietnam", "banh mi", "bánh mì",
          "laksa", "satay", "nasi goreng", "som tam", "tom yum", "green curry"], "Asian jazz"),
        (["ragu", "ragù", "bolognese", "lasagna", "lasagne", "risotto", "carbonara", "pasta", "spaghetti",
          "pizza", "gnocchi", "osso buco", "tiramisu", "pesto", "focaccia", "arrabbiata", "amatriciana"], "Italian classics"),
        (["stew", "eintopf", "goulash", "gulasch", "braise", "braised", "pot roast", "coq au vin",
          "bourguignon", "schmorbraten", "casserole", "slow cooked", "slow-cooked"], "Classical"),
        (["taco", "burrito", "enchilada", "mole", "quesadilla", "chili con carne", "guacamole", "fajita"], "Latin"),
        (["paella", "tapas", "gazpacho", "tortilla española", "patatas bravas"], "Flamenco"),
        (["curry", "dal", "daal", "dhal", "tikka", "biryani", "paneer", "masala", "korma", "vindaloo"], "Bollywood"),
        (["sushi", "ramen", "teriyaki", "katsu", "miso", "gyoza", "okonomiyaki", "udon", "yakitori"], "City pop"),
        (["kimchi", "bibimbap", "bulgogi", "tteokbokki", "japchae"], "K-pop"),
        (["croissant", "crêpe", "crepe", "ratatouille", "quiche", "soufflé", "souffle", "bouillabaisse",
          "croque", "tarte"], "French chanson"),
        (["bbq", "barbecue", "brisket", "ribs", "burger", "mac and cheese", "cornbread", "fried chicken"], "Blues"),
        (["jerk", "plantain", "ackee"], "Reggae"),
        (["jollof", "suya", "fufu", "egusi"], "Afrobeats"),
        (["feijoada", "moqueca", "pão de queijo", "brigadeiro"], "Bossa nova"),
        (["empanada", "asado", "chimichurri", "milanesa"], "Tango"),
        (["bread", "sourdough", "brot", "cake", "kuchen", "cookies", "baking"], "Solo piano"),
    ]

    /// The genre for a dish by its name or description, or nil if no rule matches.
    static func genre(for dish: String) -> String? {
        let text = " " + dish.lowercased() + " "
        for rule in rules where rule.words.contains(where: { text.contains($0) }) {
            return rule.genre
        }
        return nil
    }

    /// A genre name the AI gave back, matched to one Chef really has songs for.
    static func known(_ name: String) -> String? {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters)).lowercased()
        return MusicCatalog.byGenre.keys.first { $0.lowercased() == clean }
    }
}

@Generable
nonisolated struct DishGenreDraft {
    @Guide(description: "Exactly one genre name copied from the list")
    var genre: String
}

extension ChefAI {
    /// For dishes the rules don't know: the AI picks one genre from Chef's catalog. It never names songs.
    static func dishGenre(for dish: String) async -> String? {
        guard unavailableReason == nil, !dish.isEmpty else { return nil }
        let names = MusicCatalog.byGenre.keys.sorted().joined(separator: ", ")
        let session = LanguageModelSession(instructions: """
            You pick background music for cooking a dish: the genre that fits the dish and the country it comes from. \
            Answer with one genre from this list only: \(names). Never name songs or artists.
            """)
        guard let draft = try? await session.respond(to: "Dish: \(dish)", generating: DishGenreDraft.self).content
        else { return nil }
        return DishMusic.known(draft.genre)
    }
}

/// What the Sous chef says about the music it picked.
enum SousChefLine {
    static func music(genre: String, dish: String, language: String) -> String {
        let german = ListenLanguage.code(of: language) == "de"
        let food = dish.trimmingCharacters(in: .whitespaces)
        if german {
            return food.isEmpty ? "Ich hab dir Musik rausgesucht: \(genre). Tipp oben rechts auf die Note."
                                : "Zu \(food) passt \(genre). Die Playlist ist fertig, oben rechts bei der Note."
        }
        return food.isEmpty ? "I've put together some \(genre) for you. It's under the music button, top right."
                            : "\(genre) goes well with \(food). Your playlist is ready under the music button, top right."
    }
}
