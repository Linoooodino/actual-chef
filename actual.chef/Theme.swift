//
//  Theme.swift
//  MyApp
//
//  Created by Lino Kaethner on 27.12.26.
//
import SwiftUI
import UIKit

enum Mode: String, CaseIterable, Identifiable {
    case cook, shop, journal, friends
    var id: String { rawValue }

    var title: String { rawValue.capitalized }

    var symbol: String {
        switch self {
        case .cook: "frying.pan"
        case .shop: "cart"
        case .journal: "book"
        case .friends: "person.2"
        }
    }

    /// Matte paint colours from the asset catalog (Paint folder), each with a light and dark version.
    /// Accent: tints, icons and filled buttons.
    var color: Color { Color("\(rawValue.capitalized)Accent") }
    /// The painted wall behind the tab's screens.
    var wall: Color { Color("\(rawValue.capitalized)Wall") }
    /// Text and icons drawn on top of `color`.
    var onAccent: Color { Color("\(rawValue.capitalized)OnAccent") }

    /// Tabs shown in the app, in order.
    static let tabs: [Mode] = Mode.allCases
}

/// Matte painted wall: flat colour, soft limewash, fine grain.
struct PaintedWall: View {
    let mode: Mode

    var body: some View {
        mode.wall
            .overlay { Image("PaintWash").resizable().scaledToFill().blendMode(.softLight) }
            .overlay { Image("PaintGrain").resizable(resizingMode: .tile).blendMode(.softLight) }
            .compositingGroup()
            .clipped()
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

extension Color {
    /// Secondary text that stays readable on the painted walls (system grey is too faint).
    static let inkSecondary = Color("PaintInkSecondary")
    /// Cards and list rows on top of a wall.
    static let paintCard = Color("PaintCardFill")
}

extension View {
    /// Forms, lists and sheets: the tab's painted wall behind. Rows get `Color.paintCard` via
    /// `.listRowBackground` on a Group around the sections (it doesn't work on the Form itself).
    func paintedList(_ mode: Mode) -> some View {
        scrollContentBackground(.hidden)
            .foregroundStyle(.primary, Color.inkSecondary)     // headers and footers readable on paint
            .background { PaintedWall(mode: mode) }
    }
}
