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

    // color, wall and onAccent come from the chosen colour theme (Themes.swift).

    /// Tabs shown in the app, in order.
    static let tabs: [Mode] = Mode.allCases
}

/// The tab's painted wall in the chosen theme. "Brushed glaze" adds the brushed texture, limewash
/// and grain; off means flat colour with no texture at all. "Kintsugi" adds the gold seams on its own.
struct PaintedWall: View {
    let mode: Mode
    private var store: ThemeStore { .shared }

    var body: some View {
        mode.wall
            .overlay {
                if store.isBrushed {
                    Image("Brushed\(mode.title)").resizable().scaledToFill().blendMode(.softLight)
                }
            }
            .overlay {
                if store.isBrushed {
                    Image("PaintGrain").resizable(resizingMode: .tile).blendMode(.softLight)
                }
            }
            .overlay {
                if store.showsKintsugi { Image("Seam\(mode.title)").resizable().scaledToFill() }
            }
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
