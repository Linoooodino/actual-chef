//
//  AppIconChoice.swift
//  MyApp
//
//  The four app icons. Chrome is the main icon; the others are listed in the build setting
//  "Alternate App Icon Sets" (ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES).
//  Glaze comes in 12 versions, one per colour theme (AppIcon-Glaze-I … -T): its brushed background
//  is the theme's main (Cook) wall colour. iOS can only switch to icons built into the app, so each
//  theme has its own ready-made icon.
//

import UIKit

/// The looks Chef can wear on the Home Screen. Chrome is the one it ships with.
enum AppIconChoice: String, CaseIterable, Identifiable {
    case chrome, gold, kintsugi, glaze

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    /// The icon set's name in Assets. nil means the app's own AppIcon. Glaze follows the colour theme.
    var iconName: String? { iconName(themeID: ThemeStore.shared.theme.id) }

    func iconName(themeID: String) -> String? {
        switch self {
        case .chrome: nil
        case .glaze: "AppIcon-Glaze-\(themeID)"
        default: "AppIcon-\(title)"
        }
    }

    /// The small picture in More settings.
    var preview: String { preview(themeID: ThemeStore.shared.theme.id) }

    func preview(themeID: String) -> String {
        self == .glaze ? "IconGlaze-\(themeID)" : "Icon\(title)"
    }

    var isGold: Bool { self != .chrome }

    /// What the Home Screen shows right now.
    static var current: AppIconChoice { choice(forIconName: UIApplication.shared.alternateIconName) }

    /// Any Glaze version (or the old Clay icon) counts as Glaze.
    static func choice(forIconName name: String?) -> AppIconChoice {
        guard let name else { return .chrome }
        if name.hasPrefix("AppIcon-Glaze") || name == "AppIcon-Clay" { return .glaze }
        return allCases.first { $0.iconName == name } ?? .chrome
    }

    /// With Glaze on the Home Screen, switch it to the Glaze of the new colour theme.
    /// iOS shows its short "icon changed" message each time.
    static func followTheme() async {
        guard current == .glaze, let name = AppIconChoice.glaze.iconName,
              UIApplication.shared.alternateIconName != name else { return }
        do {
            try await UIApplication.shared.setAlternateIconName(name)
        } catch {
            print("Couldn't switch the Glaze icon to the new theme:", error)
        }
    }
}
