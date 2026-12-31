//
//  Music.swift
//  MyApp
//
//  Picking genres, and the music button in cooking and shopping mode.
//

import SwiftUI

/// Genre chips in groups, with a search field. Used in onboarding and Settings (inside a Form).
struct GenrePicker: View {
    @Binding var genres: String
    @State private var search = ""

    private var picked: Set<String> { GenrePicks.set(from: genres) }

    var body: some View {
        Section {
            TextField("Search genres", text: $search, prompt: Text("Search genres").foregroundStyle(Color.inkSecondary))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            let groups = GenrePicks.groups(matching: search)
            if groups.isEmpty {
                Text("No genre called “\(search)”.").foregroundStyle(.secondary)
            }
            ForEach(groups) { group in
                VStack(alignment: .leading, spacing: 8) {
                    Text(group.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityAddTraits(.isHeader)
                    FlowLayout(spacing: 8) {
                        ForEach(group.genres, id: \.self) { genre in
                            GenreChip(title: genre, isOn: picked.contains(genre)) {
                                genres = GenrePicks.toggled(genre, in: genres)
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        } header: {
            Text("Music you cook to")
        } footer: {
            Text(picked.isEmpty ? "Pick as many as you like." : "\(picked.count) picked")
        }
    }
}

struct GenreChip: View {
    let title: String
    let isOn: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) { chip }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var chip: some View {
        Text(title)
            .font(.subheadline)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundStyle(isOn ? Mode.cook.onAccent : Color.primary)
            .background(isOn ? AnyShapeStyle(Mode.cook.color) : AnyShapeStyle(.fill.tertiary), in: .capsule)
    }
}

/// Lays chips out left to right and wraps to a new line when the row is full.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(for: subviews, width: proposal.width ?? .infinity)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(for: subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func rows(for subviews: Subviews, width: CGFloat) -> [Row] {
        var rows = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = rows[rows.count - 1].indices.isEmpty ? size.width : rows[rows.count - 1].width + spacing + size.width
            if needed > width, !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            var row = rows[rows.count - 1]
            row.width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
            rows[rows.count - 1] = row
        }
        return rows
    }
}

/// Music button for the toolbar in cooking and shopping mode: pick where to listen,
/// then open music for this moment in that app.
struct MusicMenu: View {
    let phases: [PlaylistPhase]
    @AppStorage("musicPlatform") private var platform = MusicPlatform.spotify.rawValue
    @Environment(\.openURL) private var openURL

    private var selected: MusicPlatform { MusicPlatform(rawValue: platform) ?? .spotify }

    var body: some View {
        Menu {
            Section("Open in \(selected.rawValue)") {
                ForEach(phases) { phase in
                    Button {
                        if let url = selected.searchURL(for: phase.query) { openURL(url) }
                    } label: {
                        Label("\(phase.name): \(phase.query)", systemImage: phase.symbol)
                    }
                }
            }
            Picker("Play on", selection: $platform) {
                ForEach(MusicPlatform.allCases) { Text($0.rawValue).tag($0.rawValue) }
            }
            .pickerStyle(.menu)
        } label: {
            Label("Music", systemImage: "music.note")
        }
        .accessibilityHint("Opens music in \(selected.rawValue)")
    }
}

#Preview("Genres") {
    @Previewable @State var genres = "Pop,Jazz,Salsa"
    Form { GenrePicker(genres: $genres) }
}
