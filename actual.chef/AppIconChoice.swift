//
//  AppIconChoice.swift
//  MyApp
//
//  The four app icons. Chrome is the main icon; the other three are listed in the build setting
//  "Alternate App Icon Sets" (ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES).
//

import UIKit

/// The looks Chef can wear on the Home Screen. Chrome is the one it ships with.
enum AppIconChoice: String, CaseIterable, Identifiable {
    case chrome, gold, kintsugi, clay

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    /// The icon set's name in Assets. nil means the app's own AppIcon.
    var iconName: String? { self == .chrome ? nil : "AppIcon-\(title)" }

    /// The small picture in More settings.
    var preview: String { "Icon\(title)" }

    var isGold: Bool { self != .chrome }

    /// What the Home Screen shows right now.
    static var current: AppIconChoice {
        allCases.first { $0.iconName == UIApplication.shared.alternateIconName } ?? .chrome
    }
}
