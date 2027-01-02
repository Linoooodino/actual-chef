//
//  ScanLessons.swift
//  Chef
//
//  Teaching Chef what a scan missed. Apple's on-device AI can't be retrained by an app, so Chef
//  remembers the Chef's corrections on the iPhone and uses them on the next scans:
//  - Photos: a small cut-out of the food (only the box the Chef drew) and Vision's "feature print" of it.
//    Later photos are compared piece by piece with those prints.
//  - Receipts: a scrambled code (SHA-256) of the receipt line, never the photo or the text itself.
//

import CoreGraphics
import CryptoKit
import Foundation
import UIKit
import Vision

nonisolated enum ScanLessons {
    static let photo = "photo"
    static let receipt = "receipt"

    // MARK: Receipt lines

    /// "GOUDA JUNG SCHEIB. 2,49 A" → "gouda jung scheib": prices, numbers, tax letters and punctuation
    /// removed, so the same product matches on every receipt.
    static func normalized(_ line: String) -> String {
        let text = ReceiptLines.withoutPrice(line).lowercased()
        let letters = String(text.map { $0.isLetter ? $0 : " " })
        return letters.split(separator: " ").filter { $0.count > 1 }.joined(separator: " ")
    }

    /// The scrambled code for a receipt line. It can't be turned back into the text. nil for lines too short to tell apart.
    static func code(forLine line: String) -> String? {
        let text = normalized(line)
        guard text.count >= 3 else { return nil }
        return SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// Foods the Chef taught for receipt lines that appear again. `codes` maps line code → food name.
    static func taughtFoods(inLines lines: [String], codes: [String: String]) -> [String] {
        guard !codes.isEmpty else { return [] }
        var seen = Set<String>()
        return lines.compactMap { code(forLine: $0).flatMap { codes[$0] } }
            .filter { seen.insert($0.lowercased()).inserted }
    }

    // MARK: Photos

    /// The part of the photo inside `box` (0…1, measured from the top left).
    static func crop(_ image: CGImage, to box: CGRect) -> CGImage? {
        let width = CGFloat(image.width), height = CGFloat(image.height)
        let rect = CGRect(x: box.minX * width, y: box.minY * height, width: box.width * width, height: box.height * height)
            .integral
            .intersection(CGRect(x: 0, y: 0, width: width, height: height))
        guard rect.width >= 8, rect.height >= 8 else { return nil }
        return image.cropping(to: rect)
    }

    /// A small JPEG of the cut-out, so it takes little space.
    static func smallJPEG(_ image: CGImage, maxSide: CGFloat = 320) -> Data? {
        let photo = UIImage(cgImage: image)
        let scale = min(1, maxSide / max(photo.size.width, photo.size.height))
        let size = CGSize(width: photo.size.width * scale, height: photo.size.height * scale)
        // Scale 1, or the renderer would multiply by the screen's density (3× on iPhone).
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in photo.draw(in: CGRect(origin: .zero, size: size)) }
            .jpegData(compressionQuality: 0.8)
    }

    /// Vision's description of what an image looks like, saved so it can be compared later.
    @concurrent static func featurePrint(of image: CGImage) async throws -> Data {
        let observation = try await GenerateImageFeaturePrintRequest().perform(on: image)
        return try JSONEncoder().encode(observation)
    }

    static func decode(_ data: Data) -> FeaturePrintObservation? {
        try? JSONDecoder().decode(FeaturePrintObservation.self, from: data)
    }

    /// What Chef knows about one taught food, copied out of the database so it can be used off the main thread.
    struct Known: Sendable {
        let name: String
        let print: Data
    }

    /// Squares across the photo in three sizes, overlapping by half, where a taught food might be.
    static func regions(width: Int, height: Int) -> [CGRect] {
        let w = Double(width), h = Double(height), short = min(w, h)
        var boxes: [CGRect] = []
        for scale in [0.25, 0.4, 0.6] {
            let side = short * scale, step = side / 2
            var y = 0.0
            while y + side <= h + 0.5 {
                var x = 0.0
                while x + side <= w + 0.5 {
                    boxes.append(CGRect(x: x / w, y: y / h, width: side / w, height: side / h))
                    x += step
                }
                y += step
            }
        }
        return boxes
    }

    /// How close a piece of a new photo must look to a taught cut-out to count (smaller is more alike).
    static let matchDistance = 0.55

    /// Taught foods that appear in a new photo, closest match first.
    @concurrent static func matches(in image: CGImage, known: [Known], maxDistance: Double = matchDistance) async -> [String] {
        let prints = known.compactMap { item in decode(item.print).map { (item.name, $0) } }
        guard !prints.isEmpty else { return [] }
        var best: [String: Double] = [:]
        for box in regions(width: image.width, height: image.height) {
            guard let piece = crop(image, to: box),
                  let observation = try? await GenerateImageFeaturePrintRequest().perform(on: piece) else { continue }
            for (name, taught) in prints {
                guard let distance = try? observation.distance(to: taught), distance <= maxDistance else { continue }
                best[name] = min(best[name] ?? .infinity, distance)
            }
        }
        return best.sorted { $0.value < $1.value }.map(\.key)
    }
}
