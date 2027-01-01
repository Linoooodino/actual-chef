//
//  MoreSettingsView.swift
//  MyApp
//
//  The extended settings screen. For now: how Chef looks. More settings will go here later.
//

import SwiftUI
import UIKit

struct MoreSettingsView: View {
    @AppStorage("appearance") private var appearance = ChefAppearance.system.rawValue
    @Bindable private var store = ThemeStore.shared

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 12)]

    var body: some View {
        Form {
            Group {
                Section("Appearance") {
                    Picker("Appearance", selection: $appearance) {
                        ForEach(ChefAppearance.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
                if UIApplication.shared.supportsAlternateIcons {
                    AppIconSection()
                }
                Section {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(ChefTheme.all) { theme in
                            ThemeSwatch(theme: theme, isChosen: theme.id == store.themeID) {
                                withAnimation { store.themeID = theme.id }
                                Task { await AppIconChoice.followTheme() }   // Glaze icon takes the new colour
                            }
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("Colour theme")
                } footer: {
                    Text("Each theme gives every tab its own wall and accent. In Dark mode the accents are brass.")
                }
                Section {
                    Toggle("Brushed glaze", isOn: $store.isBrushed.animation())
                    Toggle("Kintsugi", isOn: $store.showsKintsugi.animation())
                } header: {
                    Text("Walls")
                } footer: {
                    Text("Brushed glaze gives the walls a brushed texture; off means flat colour with no texture. Kintsugi adds fine gold seams.")
                }
                MusicPlayTest()
            }
            .listRowBackground(Color.paintCard)
        }
        .paintedList(.cook)
        .tint(Mode.cook.color)
        .navigationTitle("More settings")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Four icon tiles. The chosen one has a ring and a checkmark. iOS confirms a change with its own message.
private struct AppIconSection: View {
    /// What the Home Screen really shows, so the right tile is marked after reopening the app.
    @State private var chosen = AppIconChoice.current
    @State private var failed = false

    var body: some View {
        Section {
            HStack(alignment: .top) {
                ForEach(AppIconChoice.allCases) { choice in
                    Button { Task { await pick(choice) } } label: { tile(choice) }
                        .buttonStyle(.plain)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("\(choice.title) icon")
                        .accessibilityAddTraits(choice == chosen ? [.isButton, .isSelected] : .isButton)
                }
            }
            .padding(.vertical, 4)
            .task {
                // The Clay icon was renamed Glaze: switch an old Clay icon to this theme's Glaze.
                if UIApplication.shared.alternateIconName == "AppIcon-Clay" { await AppIconChoice.followTheme() }
            }
            if failed {
                Text("Couldn't change the icon").font(.footnote).foregroundStyle(Color.paintWarn)
            }
        } header: {
            Text("App icon")
        } footer: {
            Text("The starting screen's hat matches. Glaze takes the main colour of your colour theme. iPhone confirms the change with a short message.")
        }
    }

    private func tile(_ choice: AppIconChoice) -> some View {
        let isChosen = choice == chosen
        return VStack(spacing: 6) {
            Image(choice.preview)
                .resizable()
                .scaledToFill()
                .frame(width: 62, height: 62)
                .clipShape(.rect(cornerRadius: 14))
                .overlay {
                    RoundedRectangle(cornerRadius: 14)
                        .strokeBorder(isChosen ? Color.primary : Color.primary.opacity(0.15),
                                      lineWidth: isChosen ? 3 : 1)
                }
                .overlay(alignment: .bottomTrailing) {
                    if isChosen {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title3)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(Mode.cook.onAccent, Mode.cook.color)
                            .offset(x: 6, y: 6)
                    }
                }
            Text(choice.title)
                .font(.caption.weight(isChosen ? .semibold : .regular))
                .foregroundStyle(Color.primary)
        }
    }

    /// Changes the Home Screen icon. The tile is marked only if iOS really changed it.
    private func pick(_ choice: AppIconChoice) async {
        guard choice != chosen else { return }
        do {
            try await UIApplication.shared.setAlternateIconName(choice.iconName)
            chosen = choice
            failed = false
        } catch {
            print("Changing the app icon failed:", error)
            failed = true
        }
    }
}

/// One theme in the picker: the four tab walls side by side with their accents, and the name.
private struct ThemeSwatch: View {
    let theme: ChefTheme
    let isChosen: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 0) {
                    ForEach(Mode.tabs) { mode in
                        let paint = theme.paint(for: mode)
                        Color.adaptive(light: paint.light, dark: paint.dark)
                            .overlay(alignment: .bottom) {
                                Circle()
                                    .fill(Color.adaptive(light: paint.accent, dark: ChefTheme.brass))
                                    .frame(width: 12, height: 12)
                                    .padding(.bottom, 8)
                            }
                    }
                }
                .frame(height: 64)
                .clipShape(.rect(cornerRadius: 12))
                .overlay {
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(isChosen ? Color.primary : Color.primary.opacity(0.15),
                                      lineWidth: isChosen ? 3 : 1)
                }
                HStack(spacing: 4) {
                    Text(theme.name).font(.subheadline.weight(isChosen ? .semibold : .regular))
                    if isChosen { Image(systemName: "checkmark").font(.caption.weight(.bold)) }
                }
                .foregroundStyle(Color.primary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(theme.name) theme")
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
    }
}

#Preview("More settings") {
    NavigationStack { MoreSettingsView() }
}
