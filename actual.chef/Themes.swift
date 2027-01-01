//
//  Themes.swift
//  The 12 pottery colour themes, the chosen one, and the brushed glaze switch.
//

import SwiftUI
import UIKit

/// One colour theme: a wall and an accent for each of the four tabs.
struct ChefTheme: Identifiable, Equatable {
    /// The colours of one tab, written as 0xRRGGBB.
    struct Paint: Equatable {
        let dark: UInt32     // the wall in dark mode
        let light: UInt32    // the wall in light mode
        let accent: UInt32   // the accent in light mode (dark mode always uses brass)
    }

    let id: String
    let name: String
    let note: String
    let cook: Paint
    let shop: Paint
    let journal: Paint
    let friends: Paint

    func paint(for mode: Mode) -> Paint {
        switch mode {
        case .cook: cook
        case .shop: shop
        case .journal: journal
        case .friends: friends
        }
    }

    static let brass: UInt32 = 0xEAD5AC
    static let cream: UInt32 = 0xFFF9F2
    static let defaultID = "M"     // Kiln earth

    static func with(id: String) -> ChefTheme {
        all.first { $0.id == id } ?? all.first { $0.id == defaultID } ?? all[0]
    }

    static let all: [ChefTheme] = [
        ChefTheme(id: "I", name: "Slate sea", note: "Slate from your first photo, three neighbours",
                  cook: Paint(dark: 0x3B4D53, light: 0xB6BEC2, accent: 0x2F3D43),
                  shop: Paint(dark: 0x30504A, light: 0xB3BFBF, accent: 0x27403B),
                  journal: Paint(dark: 0x2F4656, light: 0xB6BFC4, accent: 0x2B3E4E),
                  friends: Paint(dark: 0x47485A, light: 0xAAB0B9, accent: 0x353645)),
        ChefTheme(id: "J", name: "Cobalt", note: "Blue from your second photo, three neighbours",
                  cook: Paint(dark: 0x1C3E68, light: 0xB4BFCB, accent: 0x1B3C65),
                  shop: Paint(dark: 0x1E4A5E, light: 0xB1C0C6, accent: 0x1A4051),
                  journal: Paint(dark: 0x263568, light: 0xB6BDCB, accent: 0x263568),
                  friends: Paint(dark: 0x3A386A, light: 0xACB1C4, accent: 0x363464)),
        ChefTheme(id: "K", name: "Celadon", note: "Green from your third photo, three neighbours",
                  cook: Paint(dark: 0x404F4D, light: 0xB0BFC0, accent: 0x384644),
                  shop: Paint(dark: 0x3E4F40, light: 0xB2C0B9, accent: 0x364638),
                  journal: Paint(dark: 0x384F5B, light: 0xB0C1C8, accent: 0x30444F),
                  friends: Paint(dark: 0x4F4A5A, light: 0xB7B9C4, accent: 0x423E4C)),
        ChefTheme(id: "L", name: "Amber and sea", note: "The warm and cool of your fourth photo",
                  cook: Paint(dark: 0x63462A, light: 0xCFBAA5, accent: 0x513923),
                  shop: Paint(dark: 0x3C4F45, light: 0xBCC0B4, accent: 0x314339),
                  journal: Paint(dark: 0x324F6A, light: 0xB9BEC2, accent: 0x273D51),
                  friends: Paint(dark: 0x713F31, light: 0xC6AA9D, accent: 0x552F26)),
        ChefTheme(id: "M", name: "Kiln earth", note: "All warm",
                  cook: Paint(dark: 0x6B4130, light: 0xD0B9AB, accent: 0x543226),
                  shop: Paint(dark: 0x5A4A28, light: 0xCABCA7, accent: 0x473A20),
                  journal: Paint(dark: 0x5B4838, light: 0xC6BBB0, accent: 0x47372C),
                  friends: Paint(dark: 0x753A38, light: 0xC6ACA3, accent: 0x5B2E2D)),
        ChefTheme(id: "N", name: "Plum", note: "All plum",
                  cook: Paint(dark: 0x5A455C, light: 0xC7B9BB, accent: 0x473548),
                  shop: Paint(dark: 0x6A404D, light: 0xCEB9B6, accent: 0x52313B),
                  journal: Paint(dark: 0x4D486C, light: 0xC2BAC0, accent: 0x3B3652),
                  friends: Paint(dark: 0x5C2E40, light: 0xBFABA8, accent: 0x562C3C)),
        ChefTheme(id: "O", name: "Sumi ink", note: "Near black, gold stands out most",
                  cook: Paint(dark: 0x2A2E33, light: 0xC2BCB6, accent: 0x2A2E33),
                  shop: Paint(dark: 0x2C2F2A, light: 0xC2BCB3, accent: 0x2C2F2A),
                  journal: Paint(dark: 0x222A3C, light: 0xC3BEB9, accent: 0x222A3C),
                  friends: Paint(dark: 0x33282F, light: 0xB7ACA7, accent: 0x33282F)),
        ChefTheme(id: "P", name: "Sienna and ink", note: "Combination 269",
                  cook: Paint(dark: 0x5C4833, light: 0xCEBAA7, accent: 0x53412F),
                  shop: Paint(dark: 0x111314, light: 0xC3BCB5, accent: 0x111314),
                  journal: Paint(dark: 0x5B455C, light: 0xCBB7BF, accent: 0x513D52),
                  friends: Paint(dark: 0x673434, light: 0xC3ACA5, accent: 0x572D2D)),
        ChefTheme(id: "Q", name: "Clay and sky", note: "Combination 268",
                  cook: Paint(dark: 0x5C4833, light: 0xCEBAA7, accent: 0x53412F),
                  shop: Paint(dark: 0x253122, light: 0xC1BCB2, accent: 0x253122),
                  journal: Paint(dark: 0x404E4E, light: 0xD8E2DB, accent: 0x465455),
                  friends: Paint(dark: 0x594848, light: 0xD5C1BA, accent: 0x544645)),
        ChefTheme(id: "R", name: "Forest and grape", note: "Combination 348",
                  cook: Paint(dark: 0x4B4C3A, light: 0xDAD5BB, accent: 0x51523E),
                  shop: Paint(dark: 0x385237, light: 0xB8BEAB, accent: 0x2D422D),
                  journal: Paint(dark: 0x253122, light: 0xC1BCB2, accent: 0x253122),
                  friends: Paint(dark: 0x441C3D, light: 0xBFADAD, accent: 0x441C3D)),
        ChefTheme(id: "S", name: "Blossom and pine", note: "Combination 341",
                  cook: Paint(dark: 0x61453F, light: 0xDDC0B5, accent: 0x60453F),
                  shop: Paint(dark: 0x395238, light: 0xBCC0AF, accent: 0x2E412D),
                  journal: Paint(dark: 0x404E52, light: 0xCED6D3, accent: 0x455458),
                  friends: Paint(dark: 0x253122, light: 0xB3AFA3, accent: 0x253122)),
        ChefTheme(id: "T", name: "Coral and iris", note: "Combination 274",
                  cook: Paint(dark: 0x63443C, light: 0xD3B7AB, accent: 0x573D35),
                  shop: Paint(dark: 0x514C35, light: 0xC7BEA8, accent: 0x4A4630),
                  journal: Paint(dark: 0x394D65, light: 0xB7BDC6, accent: 0x324459),
                  friends: Paint(dark: 0x57465D, light: 0xC7B6BF, accent: 0x4D3D51)),
    ]
}

/// What's chosen in Settings. A view that reads it redraws when it changes.
@Observable final class ThemeStore {
    static let shared = ThemeStore()

    var themeID: String = UserDefaults.standard.string(forKey: "themeID") ?? ChefTheme.defaultID {
        didSet { UserDefaults.standard.set(themeID, forKey: "themeID") }
    }
    var isBrushed: Bool = UserDefaults.standard.object(forKey: "brushedGlaze") as? Bool ?? true {
        didSet { UserDefaults.standard.set(isBrushed, forKey: "brushedGlaze") }
    }

    /// The gold kintsugi seams, separate from the glaze.
    var showsKintsugi: Bool = UserDefaults.standard.object(forKey: "kintsugi") as? Bool ?? true {
        didSet { UserDefaults.standard.set(showsKintsugi, forKey: "kintsugi") }
    }

    var theme: ChefTheme { ChefTheme.with(id: themeID) }
}

/// Match iPhone, Light or Dark. Saved with @AppStorage("appearance").
enum ChefAppearance: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: "Match iPhone"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

extension Mode {
    private var paint: ChefTheme.Paint { ThemeStore.shared.theme.paint(for: self) }

    /// Tints, icons, filled buttons.
    var color: Color { .adaptive(light: paint.accent, dark: ChefTheme.brass) }
    var wall: Color { .adaptive(light: paint.light, dark: paint.dark) }
    /// Text and icons on `color`.
    var onAccent: Color { .adaptive(light: ChefTheme.cream, dark: paint.dark) }
}

extension Color {
    /// A colour with one value for light mode and one for dark mode.
    static func adaptive(light: UInt32, dark: UInt32) -> Color {
        let lightColor = UIColor(chefHex: light)
        let darkColor = UIColor(chefHex: dark)
        return Color(uiColor: UIColor { @Sendable traits in
            traits.userInterfaceStyle == .dark ? darkColor : lightColor
        })
    }
}

extension UIColor {
    convenience init(chefHex hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}
