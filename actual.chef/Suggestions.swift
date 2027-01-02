//
//  Suggestions.swift
//  Chef
//
//  The suggestions box in Settings: the Chef notes what's missing or wrong (a food without a drawing,
//  a wrong date, a scan that missed something). Nothing leaves the iPhone unless the Chef shares it.
//

import SwiftData
import SwiftUI

enum Suggestions {
    static let missingDrawing = "Missing drawing"
    static let wrongDate = "Wrong date"
    static let scan = "Scan"
    static let other = "Other"
    static let kinds = [missingDrawing, wrongDate, scan, other]

    static func symbol(for kind: String) -> String {
        switch kind {
        case missingDrawing: "paintbrush.pointed"
        case wrongDate: "calendar.badge.exclamationmark"
        case scan: "camera.viewfinder"
        default: "lightbulb"
        }
    }

    /// Foods the Chef has (at home or on the list) that have no drawing yet and weren't suggested already.
    static func foodsWithoutDrawing(_ names: [String], alreadySuggested: [Suggestion]) -> [String] {
        let suggested = Set(alreadySuggested.filter { $0.kind == missingDrawing }.map { $0.food.lowercased() })
        var seen = Set<String>()
        return names
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && FoodArt.match($0) == nil }
            .filter { seen.insert($0.lowercased()).inserted && !suggested.contains($0.lowercased()) }
            .sorted()
    }

    /// One line per suggestion, ready to send through Mail, Messages or Notes.
    static func shareText(_ suggestions: [Suggestion]) -> String {
        let lines = suggestions.sorted { $0.date < $1.date }.map { item in
            var line = "• \(item.kind)"
            if !item.food.isEmpty { line += ": \(item.food)" }
            if !item.text.isEmpty { line += item.food.isEmpty ? ": \(item.text)" : " (\(item.text))" }
            return line + " [\(item.date.formatted(date: .abbreviated, time: .omitted))]"
        }
        return (["Suggestions for Chef"] + lines).joined(separator: "\n")
    }

    /// Adds a suggestion unless the same one is already there.
    static func add(kind: String, text: String = "", food: String = "", in context: ModelContext) {
        let all = (try? context.fetch(FetchDescriptor<Suggestion>())) ?? []
        let duplicate = all.contains {
            $0.kind == kind && $0.food.lowercased() == food.lowercased() && $0.text == text
        }
        if !duplicate { context.insert(Suggestion(kind: kind, text: text, food: food)) }
    }
}

/// Settings → Suggestions.
struct SuggestionsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Suggestion.date, order: .reverse) private var suggestions: [Suggestion]
    @Query private var pantry: [PantryItem]
    @Query private var shopping: [ShoppingItem]
    @State private var kind = Suggestions.other
    @State private var text = ""
    @FocusState private var writing: Bool

    private var withoutDrawing: [String] {
        Suggestions.foodsWithoutDrawing(pantry.map(\.name) + shopping.map(\.name), alreadySuggested: suggestions)
    }

    var body: some View {
        Form {
            Group {
                Section {
                    Picker("Kind", selection: $kind) {
                        ForEach(Suggestions.kinds, id: \.self) { Label($0, systemImage: Suggestions.symbol(for: $0)).tag($0) }
                    }
                    TextField("What's missing or wrong?", text: $text, axis: .vertical)
                        .lineLimit(2...5)
                        .focused($writing)
                    Button("Add suggestion", systemImage: "plus.circle.fill") {
                        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        withAnimation { Suggestions.add(kind: kind, text: trimmed, in: context) }
                        text = ""
                        writing = false
                    }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                } header: {
                    Text("New suggestion")
                }

                if !withoutDrawing.isEmpty {
                    Section {
                        ForEach(withoutDrawing, id: \.self) { food in
                            HStack {
                                Text(GroceryCatalog.emoji(for: food)).accessibilityHidden(true)
                                Text(food)
                                Spacer()
                                Button("Suggest") {
                                    withAnimation { Suggestions.add(kind: Suggestions.missingDrawing, food: food, in: context) }
                                }
                                .buttonStyle(.glass)
                                .accessibilityLabel("Suggest a drawing for \(food)")
                            }
                        }
                    } header: {
                        Text("Foods without a drawing")
                    } footer: {
                        Text("From your shopping list and what you have at home.")
                    }
                }

                Section {
                    if suggestions.isEmpty {
                        Text("Nothing yet. Long-press a food without a drawing, or write one above.")
                            .foregroundStyle(Color.inkSecondary)
                    }
                    ForEach(suggestions) { item in
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.food.isEmpty ? item.kind : "\(item.kind): \(item.food)").font(.headline)
                                if !item.text.isEmpty { Text(item.text).font(.subheadline) }
                                Text(item.date, format: .dateTime.day().month().year())
                                    .font(.caption).foregroundStyle(Color.inkSecondary)
                            }
                        } icon: {
                            Image(systemName: Suggestions.symbol(for: item.kind))
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets { context.delete(suggestions[index]) }
                    }
                } header: {
                    Text("Your suggestions")
                } footer: {
                    Text("They stay on your iPhone. Share sends them as text, for example to Mail or Notes.")
                }
            }
            .listRowBackground(Color.paintCard)
        }
        .paintedList(.cook)
        .tint(Mode.cook.color)
        .navigationTitle("Suggestions")
        .toolbar {
            if !suggestions.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: Suggestions.shareText(suggestions)) {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                }
            }
        }
    }
}
