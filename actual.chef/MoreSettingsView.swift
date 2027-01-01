//
//  MoreSettingsView.swift
//  MyApp
//
//  The extended settings screen. For now: how Chef looks. More settings will go here later.
//

import SwiftUI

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
                Section {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(ChefTheme.all) { theme in
                            ThemeSwatch(theme: theme, isChosen: theme.id == store.themeID) {
                                withAnimation { store.themeID = theme.id }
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
                AppIconPicker()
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
