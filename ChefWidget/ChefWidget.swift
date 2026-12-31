//
//  ChefWidget.swift
//  ChefWidget
//
//  Home-screen widget with what's still on the Chef shopping list.
//

import WidgetKit
import SwiftUI
import UIKit

/// Same format the app writes into the shared App Group (see ShoppingSnapshot in the app).
struct ListItem: Codable, Hashable {
    let name: String
    let amount: String
    let emoji: String
}

struct ListEntry: TimelineEntry {
    let date: Date
    let items: [ListItem]
}

struct Provider: TimelineProvider {
    private static let sample = [ListItem(name: "Tomatoes", amount: "", emoji: "🍅"),
                                 ListItem(name: "Milk", amount: "2×", emoji: "🥛"),
                                 ListItem(name: "Parmesan", amount: "", emoji: "🧀")]

    func placeholder(in context: Context) -> ListEntry { ListEntry(date: .now, items: Self.sample) }

    func getSnapshot(in context: Context, completion: @escaping (ListEntry) -> Void) {
        let items = Self.load()
        completion(ListEntry(date: .now, items: context.isPreview && items.isEmpty ? Self.sample : items))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ListEntry>) -> Void) {
        // The app asks for a reload whenever the list changes, so no regular refresh is needed.
        completion(Timeline(entries: [ListEntry(date: .now, items: Self.load())], policy: .never))
    }

    static func load() -> [ListItem] {
        guard let data = UserDefaults(suiteName: "group.com.linokaethner.chef")?.data(forKey: "shoppingList"),
              let items = try? JSONDecoder().decode([ListItem].self, from: data) else { return [] }
        return items
    }
}

struct ChefWidgetEntryView: View {
    var entry: ListEntry
    @Environment(\.widgetFamily) private var family

    private var limit: Int {
        switch family {
        case .systemSmall: 4
        case .systemMedium: 8
        default: 16
        }
    }
    /// The Shop accent from the app's paint palette: dark sage (#323E20) in light mode, pale sage (#D6E2B9) in dark.
    private let green = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0xD6 / 255, green: 0xE2 / 255, blue: 0xB9 / 255, alpha: 1)
            : UIColor(red: 0x32 / 255, green: 0x3E / 255, blue: 0x20 / 255, alpha: 1)
    })

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("Shopping", systemImage: "cart.fill")
                    .font(.headline)
                    .foregroundStyle(green)
                Spacer()
                Text("\(entry.items.count)")
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            if entry.items.isEmpty {
                Spacer()
                Text("All done 🎉").font(.subheadline).foregroundStyle(.secondary)
                Spacer()
            } else {
                let shown = Array(entry.items.prefix(limit))
                let columns = family == .systemSmall ? 1 : 2
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: columns),
                          alignment: .leading, spacing: 4) {
                    ForEach(shown, id: \.self) { item in
                        HStack(spacing: 4) {
                            Text(item.emoji)
                            Text(item.name).lineLimit(1)
                            if !item.amount.isEmpty {
                                Text(item.amount).foregroundStyle(.secondary)
                            }
                        }
                        .font(.subheadline)
                    }
                }
                if entry.items.count > shown.count {
                    Text("+ \(entry.items.count - shown.count) more").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
        }
        .widgetURL(URL(string: "chef://shop"))
    }
}

struct ChefWidget: Widget {
    let kind: String = "ChefWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            ChefWidgetEntryView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Shopping list")
        .description("What's still on your Chef list.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

#Preview(as: .systemMedium) {
    ChefWidget()
} timeline: {
    ListEntry(date: .now, items: [ListItem(name: "Tomatoes", amount: "", emoji: "🍅"),
                                  ListItem(name: "Milk", amount: "2×", emoji: "🥛"),
                                  ListItem(name: "Mince", amount: "500 g", emoji: "🥩")])
    ListEntry(date: .now, items: [])
}
