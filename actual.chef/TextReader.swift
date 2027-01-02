//
//  TextReader.swift
//  MyApp
//
//  Reads printed text (leaflets, receipts) on the iPhone with Vision. Nothing is saved or sent anywhere.
//

import CoreGraphics
import Vision

enum TextReader {
    enum Layout {
        /// Leaflets: tiles in columns, read each column top to bottom, left column first.
        case columns
        /// Receipts: one line per row, product on the left and price on the right joined together.
        case rows
    }

    /// A piece of text and where it is on the page (0…1, y measured from the top).
    struct Piece: Equatable {
        var text: String
        var minX: Double
        var midY: Double
        var height: Double
    }

    /// The text lines in an image at full resolution, German first, in reading order.
    static func lines(in image: CGImage, layout: Layout) async throws -> [String] {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = [Locale.Language(identifier: "de-DE"), Locale.Language(identifier: "en-US")]
        request.usesLanguageCorrection = true
        let observations = try await request.perform(on: image)
        let pieces: [Piece] = observations.compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string.trimmingCharacters(in: .whitespaces),
                  !text.isEmpty else { return nil }
            let box = observation.boundingBox
            // Vision measures y from the bottom; flip it so smaller means higher up.
            return Piece(text: text, minX: box.origin.x, midY: 1 - (box.origin.y + box.height / 2), height: box.height)
        }
        return order(pieces, layout: layout)
    }

    /// One piece of text and where it is (0…1, from the top left), for tapping a line on a receipt.
    struct Box: Identifiable, Equatable {
        let id = UUID()
        var text: String
        var rect: CGRect
    }

    /// Every piece of text in an image with its place. Only kept in memory while the Chef points at a line.
    static func boxes(in image: CGImage) async throws -> [Box] {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = [Locale.Language(identifier: "de-DE"), Locale.Language(identifier: "en-US")]
        let observations = try await request.perform(on: image)
        return observations.compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string.trimmingCharacters(in: .whitespaces),
                  !text.isEmpty else { return nil }
            let box = observation.boundingBox
            // Vision measures y from the bottom; flip it so the rectangle is measured from the top.
            return Box(text: text, rect: CGRect(x: box.origin.x, y: 1 - box.origin.y - box.height,
                                                width: box.width, height: box.height))
        }
    }

    /// Puts recognised pieces in reading order (separate from Vision so it can be tested).
    static func order(_ pieces: [Piece], layout: Layout) -> [String] {
        switch layout {
        case .columns:
            // Left edges that line up (within 8 % of the width) belong to the same column.
            var columns: [[Piece]] = []
            for piece in pieces.sorted(by: { $0.minX < $1.minX }) {
                if let last = columns.last?.first, piece.minX - last.minX < 0.08 {
                    columns[columns.count - 1].append(piece)
                } else {
                    columns.append([piece])
                }
            }
            return columns.flatMap { $0.sorted { $0.midY < $1.midY }.map(\.text) }
        case .rows:
            // Pieces whose middles are within half a line of each other are on the same row.
            var rows: [[Piece]] = []
            for piece in pieces.sorted(by: { $0.midY < $1.midY }) {
                if let first = rows.last?.first, abs(piece.midY - first.midY) < max(first.height, piece.height) * 0.5 {
                    rows[rows.count - 1].append(piece)
                } else {
                    rows.append([piece])
                }
            }
            return rows.map { $0.sorted { $0.minX < $1.minX }.map(\.text).joined(separator: " ") }
        }
    }
}
