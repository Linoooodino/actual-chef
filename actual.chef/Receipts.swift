//
//  Receipts.swift
//  MyApp
//
//  Turning a German till receipt into food for "At home". The photo and its text are only held in
//  memory while reading: never saved, never printed to the log (receipts can show card and loyalty numbers).
//

import Foundation
import FoundationModels
import SwiftUI
import UIKit
import VisionKit

nonisolated enum ReceiptLines {
    /// Lines that are never food: deposit, discounts, totals, tax, payment, card and loyalty lines, shop details.
    private static let skipWords = [
        "pfand", "leergut", "rabatt", "nachlass", "coupon", "gutschein", "aktion", "summe", "zwischensumme", "total",
        "zu zahlen", "gesamt", "mwst", "ust", "steuer", "netto", "brutto", "bar", "rückgeld", "rueckgeld", "gegeben",
        "kartenzahlung", "karte", "ec-", "girocard", "visa", "mastercard", "maestro", "kontaktlos", "terminal",
        "trace", "beleg", "bon", "kasse", "kassierer", "tse", "signatur", "transaktion", "payback", "punkte",
        "kunden", "iban", "bic", "datum", "uhrzeit", "uhr", "filiale", "markt", "str.", "straße", "strasse", "tel",
        "www", "danke", "vielen dank", "öffnungszeiten", "steuer-nr", "ust-id", "stk x", "x stk", "eur",
    ]

    /// True for lines that are clearly not a product.
    static func isSkipped(_ line: String) -> Bool {
        let lower = " " + line.lowercased() + " "
        let letters = line.filter(\.isLetter).count
        if letters < 3 { return true }                                           // prices, numbers, dashes
        if lower.range(of: #"-\s?\d+[.,]\d{2}"#, options: .regularExpression) != nil { return true }   // -0,50 discount
        return skipWords.contains { word in
            // Whole words only, so "Barilla" isn't "bar" and "Karotten" isn't "karte".
            lower.range(of: #"(^|[^a-zäöüß])"# + NSRegularExpression.escapedPattern(for: word) + #"($|[^a-zäöüß])"#,
                        options: .regularExpression) != nil
        }
    }

    /// "H-MILCH 3,5%   1,19 A" → "H-MILCH 3,5%": drops the price and tax letter at the end.
    static func withoutPrice(_ line: String) -> String {
        line.replacingOccurrences(of: #"\s+\d+[.,]\d{2}\s*[A-Z]?\s*\*?$"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"^\d+\s*[xX]\s+"#, with: "", options: .regularExpression)   // "2 x "
            .trimmingCharacters(in: .whitespaces)
    }

    /// The product lines of a receipt, price removed.
    static func productLines(_ lines: [String]) -> [String] {
        lines.filter { !isSkipped($0) }.map(withoutPrice).filter { $0.filter(\.isLetter).count >= 3 }
    }
}

@Generable
nonisolated struct ReceiptItem {
    @Guide(description: "The receipt line, copied exactly")
    var line: String
    @Guide(description: "Short English food name like 'Milk', 'Oat milk', 'Bananas', 'Pasta'. Empty if it is not food or drink")
    var english: String
}

@Generable
nonisolated struct ReceiptItems {
    var items: [ReceiptItem]
}

extension ChefAI {
    /// Names the food on German receipt lines, a few lines at a time so long receipts fit.
    static func receiptFoods(fromLines lines: [String]) async throws -> [String] {
        var names: [String] = []
        for start in stride(from: 0, to: lines.count, by: 12) {
            let chunk = lines[start..<min(start + 12, lines.count)].joined(separator: "\n")
            let session = LanguageModelSession(instructions: """
                You read German supermarket receipt lines. Receipts shorten words, e.g. "H-MILCH 3,5%" is milk, \
                "BIO BANANE" is bananas, "SPAGH." is pasta. For each line give a short English food name. \
                Leave it empty for anything that is not food or drink, like detergent or bags.
                """)
            let items = try await session.respond(to: "Receipt lines:\n\(chunk)", generating: ReceiptItems.self).content.items
            names += items.map(\.english).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        }
        return names
    }
}

enum ReceiptReader {
    /// Food on the receipt, ready for the review list. With Apple Intelligence the names are in English
    /// and matched to the catalog; without it you get the product lines (switched off) to pick yourself.
    /// `taught` maps the scrambled codes of receipt lines the Chef taught to their food; those come back
    /// as `taughtNames` even when the AI misses them.
    static func foods(in images: [CGImage], taught: [String: String] = [:]) async throws
        -> (names: [String], usedAI: Bool, taughtNames: [String]) {
        var lines: [String] = []
        for image in images { lines += try await TextReader.lines(in: image, layout: .rows) }
        let taughtNames = ScanLessons.taughtFoods(inLines: lines, codes: taught)
        let products = ReceiptLines.productLines(lines)
        if ChefAI.unavailableReason == nil, let english = try? await ChefAI.receiptFoods(fromLines: products),
           !english.isEmpty {
            return (english.map { OfferMatching.catalogName(for: $0) ?? $0 }, true, taughtNames)
        }
        return (products, false, taughtNames)
    }

    /// The photo at full size, turned upright, for reading small print.
    static func uprightImage(from data: Data) -> CGImage? {
        guard let photo = UIImage(data: data) else { return nil }
        if photo.imageOrientation == .up { return photo.cgImage }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: photo.size, format: format).image { _ in
            photo.draw(at: .zero)
        }.cgImage
    }

    /// To-buy items on the shopping list with the same name as something on the receipt
    /// (whole names only: "Oat milk" on the receipt doesn't tick off "Milk").
    static func listItems(matching names: [String], in list: [ShoppingItem]) -> [ShoppingItem] {
        let keys = Set(names.map { OfferMatching.key(OfferMatching.catalogName(for: $0) ?? $0) })
        return list.filter { !$0.done && keys.contains(OfferMatching.key(OfferMatching.catalogName(for: $0.name) ?? $0.name)) }
    }

    /// Where bought food usually goes.
    static func place(for name: String) -> String {
        GroceryCatalog.pantryPlace(for: GroceryCatalog.category(for: name))
    }
}

/// VisionKit's document camera: straightens and sharpens the receipt. Pages are handed back in memory only.
struct DocumentCamera: UIViewControllerRepresentable {
    let onFinish: ([CGImage]) -> Void

    static var isAvailable: Bool { VNDocumentCameraViewController.isSupported }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let onFinish: ([CGImage]) -> Void
        init(onFinish: @escaping ([CGImage]) -> Void) { self.onFinish = onFinish }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFinishWith scan: VNDocumentCameraScan) {
            onFinish((0..<scan.pageCount).compactMap { scan.imageOfPage(at: $0).cgImage })
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { onFinish([]) }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            onFinish([])
        }
    }
}
