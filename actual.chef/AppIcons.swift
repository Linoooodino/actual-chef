//
//  AppIcons.swift
//  MyApp
//
//  The four app icons you can pick in More settings. Chrome is the main icon; the others are
//  "alternate icons" listed in the build setting ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES.
//

import SwiftUI
import UIKit

enum ChefIcon: String, CaseIterable, Identifiable {
    case chrome, gold, kintsugi, clay

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    /// The icon set's name for iOS; nil means the main icon.
    var iconName: String? {
        switch self {
        case .chrome: nil
        case .gold: "AppIcon-Gold"
        case .kintsugi: "AppIcon-Kintsugi"
        case .clay: "AppIcon-Clay"
        }
    }

    /// A small picture of the icon for the picker (light and dark versions).
    var preview: String { "Icon\(title)" }

    /// The gold icons get the gold hat on the starting screen.
    var isGold: Bool { self != .chrome }

    init(iconName: String?) {
        self = Self.allCases.first { $0.iconName == iconName } ?? .chrome
    }
}

/// Picks the app icon. iOS shows its own little "You have changed the icon" message.
struct AppIconPicker: View {
    /// Remembered so the starting screen can show the matching hat.
    @AppStorage("appIcon") private var saved = ChefIcon.chrome.rawValue
    @State private var problem: String?

    private var chosen: ChefIcon { ChefIcon(rawValue: saved) ?? .chrome }

    var body: some View {
        Section {
            HStack(spacing: 12) {
                ForEach(ChefIcon.allCases) { icon in
                    Button { choose(icon) } label: {
                        VStack(spacing: 6) {
                            Image(icon.preview)
                                .resizable()
                                .scaledToFit()
                                .clipShape(.rect(cornerRadius: 14))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 14)
                                        .strokeBorder(icon == chosen ? Color.primary : Color.primary.opacity(0.15),
                                                      lineWidth: icon == chosen ? 3 : 1)
                                }
                            Text(icon.title)
                                .font(.caption.weight(icon == chosen ? .semibold : .regular))
                                .foregroundStyle(Color.primary)
                        }
                    }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("\(icon.title) icon")
                    .accessibilityAddTraits(icon == chosen ? [.isButton, .isSelected] : .isButton)
                }
            }
            .padding(.vertical, 4)
            if let problem { Text(problem).font(.footnote).foregroundStyle(Color.paintWarn) }
        } header: {
            Text("App icon")
        } footer: {
            Text("Gold, Kintsugi and Clay also give the starting screen a gold hat.")
        }
        .onAppear {
            // Trust what iOS really shows, in case it was changed some other way.
            saved = ChefIcon(iconName: UIApplication.shared.alternateIconName).rawValue
        }
    }

    private func choose(_ icon: ChefIcon) {
        guard icon != chosen else { return }
        guard UIApplication.shared.supportsAlternateIcons else {
            problem = "This iPhone doesn't allow changing the icon."
            return
        }
        Task {
            do {
                try await UIApplication.shared.setAlternateIconName(icon.iconName)
                saved = icon.rawValue
                problem = nil
            } catch {
                print("Changing the app icon failed:", error)
                problem = "Couldn't change the icon. Please try again."
            }
        }
    }
}
