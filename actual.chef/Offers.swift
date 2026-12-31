//
//  Offers.swift
//  MyApp
//
//  Weekly offers of your supermarket chain, kept only on this iPhone.
//  No prices, no leaflet images, no network: offers come from a leaflet you scan,
//  ones you type in, or demo data. A kaufDA source can be added later as another
//  `OfferSource`, but only with their written permission and documentation.
//

import Foundation

/// One product on offer at a chain.
nonisolated struct StoreOffer: Codable, Identifiable, Equatable, Sendable {
    enum Source: String, Codable, Sendable { case leaflet, manual, demo }

    var id = UUID()
    /// Chain display name, e.g. "REWE".
    var chain: String
    /// The product as written in the leaflet, e.g. "Weihenstephan H-Milch 3,5 %".
    var product: String
    /// The shopping-list name it matches ("Milk"), or nil if it matches nothing.
    var item: String?
    var validFrom: Date
    var validUntil: Date
    var source: Source

    /// Valid on this day (from the start of `validFrom` to the end of `validUntil`).
    func isValid(on date: Date = .now, calendar: Calendar = .current) -> Bool {
        let start = calendar.startOfDay(for: validFrom)
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: validUntil)) ?? validUntil
        return date >= start && date < end
    }
}

/// Anywhere offers can come from. Today: offers saved on the phone and demo offers.
protocol OfferSource {
    var name: String { get }
    func offers(for chain: String) async throws -> [StoreOffer]
}

/// Offers you scanned or typed, saved as JSON in UserDefaults like `MyStore`.
struct SavedOffers: OfferSource {
    static let key = "storeOffers"
    var defaults: UserDefaults = .standard
    var name: String { "On this iPhone" }

    func offers(for chain: String) async throws -> [StoreOffer] {
        load().filter { $0.chain == chain }
    }

    func load() -> [StoreOffer] { Self.decode(defaults.data(forKey: Self.key)) }

    func save(_ offers: [StoreOffer]) {
        defaults.set(try? JSONEncoder().encode(offers), forKey: Self.key)
    }

    /// Adds offers, replacing older ones for the same chain and list item so nothing is doubled.
    func add(_ new: [StoreOffer]) {
        var all = load()
        for offer in new {
            all.removeAll { $0.chain == offer.chain && $0.product.caseInsensitiveCompare(offer.product) == .orderedSame }
            all.append(offer)
        }
        save(all)
    }

    /// Forgets offers that ended more than a week ago.
    func removeExpired(now: Date = .now) {
        let cutoff = Calendar.current.date(byAdding: .day, value: -7, to: now) ?? now
        save(load().filter { $0.validUntil >= cutoff })
    }

    static func decode(_ data: Data?) -> [StoreOffer] {
        data.flatMap { try? JSONDecoder().decode([StoreOffer].self, from: $0) } ?? []
    }
}

/// A few made-up offers for showing the app.
struct DemoOfferSource: OfferSource {
    var name: String { "Demo" }
    var now: Date = .now

    func offers(for chain: String) async throws -> [StoreOffer] {
        let until = OfferDates.comingSaturday(from: now)
        let products: [(String, String?)] = [
            ("Weihenstephan H-Milch 3,5 %", "Milk"), ("Barilla Spaghetti No. 5", "Pasta"),
            ("Rispentomaten", "Tomatoes"), ("Kerrygold Irische Butter", "Butter"),
            ("Oatly Haferdrink", "Oat milk"), ("Ariel Waschmittel", nil),
        ]
        return products.map {
            StoreOffer(chain: chain, product: $0.0, item: $0.1, validFrom: now, validUntil: until, source: .demo)
        }
    }
}

enum OfferDates {
    /// The coming Saturday (today if it is Saturday): leaflets usually run Monday to Saturday.
    static func comingSaturday(from date: Date = .now, calendar: Calendar = .current) -> Date {
        let day = calendar.startOfDay(for: date)
        let weekday = calendar.component(.weekday, from: day)          // 1 = Sunday … 7 = Saturday
        return calendar.date(byAdding: .day, value: (7 - weekday + 7) % 7, to: day) ?? day
    }
}

/// Which chain a store belongs to, from its name.
enum StoreChain {
    /// Display names for the keywords in `StoreLinks.chains`.
    private static let names: [String: String] = [
        "rewe": "REWE", "edeka": "EDEKA", "lidl": "Lidl", "aldi süd": "Aldi Süd", "aldi sud": "Aldi Süd",
        "aldi nord": "Aldi Nord", "aldi": "Aldi", "kaufland": "Kaufland", "penny": "Penny", "netto": "Netto",
        "norma": "Norma", "globus": "Globus", "tegut": "tegut",
    ]

    /// "REWE City Alexanderplatz" → "REWE". Only whole words count, so "Brewery" isn't REWE.
    static func chain(forStoreNamed name: String) -> String? {
        let words = OfferMatching.key(name).split(separator: " ").map(String.init)
        for chain in StoreLinks.chains {
            let keyword = OfferMatching.key(chain.keyword).split(separator: " ").map(String.init)
            let found = words.indices.contains { start in
                start + keyword.count <= words.count && Array(words[start..<start + keyword.count]) == keyword
            }
            if found { return names[chain.keyword] }
        }
        return nil
    }
}

/// Matching offers to the shopping list: always the whole name, never part of it.
enum OfferMatching {
    /// "  H-Milch,  3,5 % " → "h milch 3 5": lower case, no accents, punctuation as spaces, single spaces.
    static func key(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "de_DE"))
        let spaced = folded.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " }
        return String(spaced).split(separator: " ").joined(separator: " ")
    }

    /// Other whole names for catalog items, as the model or a person might write them.
    private static let synonyms: [String: String] = [
        "spaghetti": "Pasta", "penne": "Pasta", "noodles": "Pasta", "fusilli": "Pasta",
        "chicken breast": "Chicken", "chicken fillet": "Chicken", "minced beef": "Minced meat", "mince": "Minced meat",
        "ground beef": "Minced meat", "oat drink": "Oat milk", "tomato": "Tomatoes", "cherry tomatoes": "Tomatoes",
        "banana": "Bananas", "apple": "Apples", "potato": "Potatoes", "onion": "Onions", "carrot": "Carrots",
        "lemon": "Lemons", "pepper": "Peppers", "bell peppers": "Peppers", "egg": "Eggs", "yoghurt": "Yogurt",
        "chocolate bar": "Chocolate", "chips": "Crisps", "biscuits": "Cookies", "juice": "Orange juice",
    ]

    /// The catalog name for an English shopping name, or nil. "Oat milk" stays "Oat milk", never "Milk".
    static func catalogName(for english: String) -> String? {
        let wanted = key(english)
        guard !wanted.isEmpty else { return nil }
        if let item = GroceryCatalog.allItems.first(where: { key($0.name) == wanted }) { return item.name }
        return synonyms[wanted]
    }

    /// The offer for a list item at your chain today, if there is one.
    static func offer(for itemName: String, chain: String?, in offers: [StoreOffer], on date: Date = .now) -> StoreOffer? {
        guard let chain else { return nil }
        let wanted = key(itemName)
        return offers.first { offer in
            offer.chain == chain && offer.isValid(on: date) && offer.item.map(key) == wanted
        }
    }
}

import SwiftUI
import UIKit

/// Small "REWE · on offer" capsule. Shows the image asset "StoreLogo-<chain>" instead of the name if one exists.
struct OfferTag: View {
    let chain: String
    var large = false

    var body: some View {
        HStack(spacing: 4) {
            if UIImage(named: "StoreLogo-\(chain)") != nil {
                Image("StoreLogo-\(chain)")
                    .resizable()
                    .scaledToFit()
                    .frame(height: large ? 16 : 12)
            } else {
                Text(chain).fontWeight(.heavy)
            }
            Text("· on offer")
        }
        .font(large ? .caption : .caption2)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .foregroundStyle(Color.black)
        .background(Color.yellow, in: .capsule)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("On offer at \(chain)")
    }
}

extension OfferMatching {
    /// Your chain and its saved offers, as the shopping list needs them.
    static func current(offersData: Data) -> (chain: String?, offers: [StoreOffer]) {
        let chain = MyStore.saved.flatMap { StoreChain.chain(forStoreNamed: $0.name) }
        return (chain, SavedOffers.decode(offersData))
    }
}

/// One product from a leaflet scan or typed by hand, waiting for you to check it.
struct OfferCandidate: Identifiable, Equatable {
    let id = UUID()
    var product: String
    var item: String?
    var include: Bool
}

enum LeafletReader {
    /// Lines that can't be a product name: prices ("1,29 €"), amounts ("500-g-Packung"), dates, tiny bits.
    static func looksLikeProduct(_ line: String) -> Bool {
        let letters = line.filter(\.isLetter).count
        guard letters >= 3 else { return false }
        let lower = line.lowercased()
        let notProducts = ["€", "packung", "flasche", "stück", "gültig", "angebot", "kw ", "je kg", "1 kg =", "statt", "uvp"]
        if notProducts.contains(where: lower.contains) && letters < 12 { return false }
        let amount = #"^[\d.,\s]+(-)?\s?(g|kg|l|ml|cl|wl)\b"#
        return lower.range(of: amount, options: .regularExpression) == nil
    }

    /// Reads a leaflet screenshot on the phone. With Apple Intelligence the products are matched to
    /// your list; without it you get the text lines to pick from. The image is never stored.
    static func candidates(from image: CGImage) async throws -> (rows: [OfferCandidate], usedAI: Bool) {
        let lines = try await TextReader.lines(in: image, layout: .columns)
        if ChefAI.unavailableReason == nil, let products = try? await ChefAI.leafletProducts(fromLines: lines) {
            var seen = Set<String>()
            let rows = products.compactMap { product -> OfferCandidate? in
                let printed = product.printed.trimmingCharacters(in: .whitespaces)
                guard !printed.isEmpty, !product.english.isEmpty,
                      seen.insert(OfferMatching.key(printed)).inserted else { return nil }
                let item = OfferMatching.catalogName(for: product.english)
                return OfferCandidate(product: printed, item: item, include: item != nil)
            }
            if !rows.isEmpty { return (rows, true) }
        }
        let rows = lines.filter(looksLikeProduct).map { OfferCandidate(product: $0, item: nil, include: false) }
        return (rows, false)
    }
}
