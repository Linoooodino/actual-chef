//
//  FriendsView.swift
//  MyApp
//

import SwiftUI
import SwiftData

/// Friends tab: one chat per dish (like Messages), or the people who rated your cooking.
struct FriendsView: View {
    enum Page: String, CaseIterable { case dishes = "Dishes", people = "People" }

    @Environment(\.modelContext) private var context
    @AppStorage("friendsPage") private var page = Page.dishes
    @State private var isAdding = false
    @State private var isPickingDish = false
    /// A dish picked from (+), opened on top of the list.
    @State private var openDish: PersistentIdentifier?

    var body: some View {
        Group {
            switch page {
            case .dishes: DishChatList()
            case .people: PeopleList(isAdding: $isAdding)
            }
        }
        .navigationTitle("Friends")
        .safeAreaBar(edge: .top) {
            Picker("Show", selection: $page) {
                ForEach(Page.allCases, id: \.self) { Text($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Open a dish's chat", systemImage: "bubble.left.and.bubble.right") { isPickingDish = true }
                    Button("Add rating", systemImage: "star") { isAdding = true }
                } label: {
                    Label("New", systemImage: "plus")
                        .foregroundStyle(Mode.friends.color)     // the system draws it green otherwise
                }
            }
        }
        .sheet(isPresented: $isAdding) { AddRatingView() }
        .sheet(isPresented: $isPickingDish) {
            DishPickerView { id in
                page = .dishes
                openDish = id
            }
        }
        .navigationDestination(item: $openDish) { id in
            if let meal = context.model(for: id) as? Meal {
                DishChatView(dish: .meal(meal))
            } else if let plan = context.model(for: id) as? ProjectPlan {
                DishChatView(dish: .plan(plan))
            }
        }
    }
}

/// Every meal and planned meal once, newest activity first, with search.
struct DishChatList: View {
    @Environment(\.modelContext) private var context
    @Query private var meals: [Meal]
    @Query private var plans: [ProjectPlan]
    @State private var search = ""
    @State private var clearing: DishChat.Row?

    var body: some View {
        let all = DishChat.rows(meals: meals, plans: plans)
        let rows = DishChat.filter(all, search: search)
        List {
            Group {
                ForEach(rows) { row in
                    NavigationLink {
                        DishChatView(dish: row.dish)
                    } label: {
                        DishChatRow(row: row)
                    }
                    .swipeActions(edge: .trailing) {
                        if row.messageCount > 0 {
                            Button("Clear chat", systemImage: "trash", role: .destructive) { clearing = row }
                        }
                    }
                }
            }
            .listRowBackground(Color.paintCard)
        }
        .searchable(text: $search, prompt: "Dishes, friends, messages")
        .overlay {
            if all.isEmpty {
                ContentUnavailableView("Cook something, then talk about it here.",
                                       systemImage: "bubble.left.and.bubble.right")
            } else if rows.isEmpty {
                ContentUnavailableView.search(text: search)
            }
        }
        .confirmationDialog("Clear the chat about \(clearing?.title ?? "this dish")?",
                            isPresented: Binding(get: { clearing != nil }, set: { if !$0 { clearing = nil } }),
                            titleVisibility: .visible, presenting: clearing) { row in
            Button("Clear chat", role: .destructive) {
                withAnimation { DishChat.clearChat(row, in: context) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Only the messages are deleted. The dish, its photo and your friends' ratings stay.")
        }
    }
}

struct DishChatRow: View {
    let row: DishChat.Row
    @ScaledMetric(relativeTo: .headline) private var size = 52

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let photo = row.photo {
                    MealThumbnail(photo: photo)
                } else {
                    Circle().fill(Mode.friends.color.opacity(0.15))
                        .overlay { Text("🍴").font(.title2) }
                }
            }
            .frame(width: size, height: size)
            .clipShape(.circle)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(row.title).font(.headline).lineLimit(1)
                    Spacer()
                    Text(DishChat.dayText(row.lastActivity))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                HStack(alignment: .firstTextBaseline) {
                    Text(row.preview)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    Spacer()
                    if row.isPlan {
                        Text("Planned").font(.caption.weight(.semibold)).foregroundStyle(Mode.friends.color)
                    } else if let average = row.friendsAverage {
                        Label(average.formatted(.number.precision(.fractionLength(1))), systemImage: "star.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.star)
                    }
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        var parts = [row.title, DishChat.dayText(row.lastActivity), row.preview]
        if row.isPlan { parts.append("planned") }
        if let average = row.friendsAverage {
            parts.append("friends \(average.formatted(.number.precision(.fractionLength(0...1)))) stars")
        }
        return parts.joined(separator: ", ")
    }
}

/// (+) → "Open a dish's chat": pick any meal or plan.
struct DishPickerView: View {
    let onPick: (PersistentIdentifier) -> Void
    @Environment(\.dismiss) private var dismiss
    @Query private var meals: [Meal]
    @Query private var plans: [ProjectPlan]
    @State private var search = ""

    var body: some View {
        NavigationStack {
            let rows = DishChat.filter(DishChat.rows(meals: meals, plans: plans), search: search)
            List(rows) { row in
                Button {
                    dismiss()
                    onPick(row.id)
                } label: {
                    LabeledContent(row.title, value: row.isPlan ? "Planned" : DishChat.dayText(row.lastActivity))
                }
                .tint(.primary)
                .listRowBackground(Color.paintCard)
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always))
            .paintedList(.friends)
            .overlay {
                if rows.isEmpty { ContentUnavailableView("No dishes yet", systemImage: "fork.knife") }
            }
            .navigationTitle("Open a dish's chat")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
            }
        }
    }
}

/// One dish's chat. For now you can read it; writing, replies and "Cooked with" come in the next stage.
struct DishChatView: View {
    let dish: DishChat.Row.Dish

    private var title: String {
        switch dish {
        case .meal(let meal): meal.title
        case .plan(let plan): plan.title
        }
    }

    private var cookedWith: [String] {
        switch dish {
        case .meal(let meal): DishChat.clean(meal.cookedWith)
        case .plan(let plan): DishChat.clean(plan.cookedWith)
        }
    }

    private var items: [DishChat.Item] {
        switch dish {
        case .meal(let meal): DishChat.items(messages: meal.messages, ratings: meal.ratings)
        case .plan(let plan): DishChat.items(messages: plan.messages)
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                DishChatHeader(dish: dish)
                    .padding(.bottom, 8)
                if items.isEmpty {
                    Text("No messages yet.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.top, 24)
                }
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    ChatBubble(item: item)
                }
                let waiting = DishChat.waitingFor(cookedWith: cookedWith, items: items)
                if !waiting.isEmpty {
                    Text("Waiting for " + waiting.joined(separator: ", "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding()
        }
        .defaultScrollAnchor(.bottom)
        .background { PaintedWall(mode: .friends) }
        .navigationTitle(title)
        .navigationSubtitle(cookedWith.isEmpty ? "Just you" : "with " + cookedWith.joined(separator: ", "))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Photo, date, your stars, friends' average and a link to the journal entry; for plans, when it's planned.
struct DishChatHeader: View {
    let dish: DishChat.Row.Dish

    var body: some View {
        switch dish {
        case .meal(let meal):
            VStack(alignment: .leading, spacing: 10) {
                if meal.photo != nil {
                    MealThumbnail(photo: meal.photo)
                        .frame(height: 160)
                        .frame(maxWidth: .infinity)
                        .clipShape(.rect(cornerRadius: 16))
                }
                HStack {
                    Text(meal.date, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                    Spacer()
                    if meal.stars > 0 {
                        Text("You")
                        StarsLabel(stars: meal.stars)
                    }
                }
                HStack {
                    if !meal.ratings.isEmpty {
                        let average = Double(meal.ratings.map(\.stars).reduce(0, +)) / Double(meal.ratings.count)
                        Label("Friends \(average.formatted(.number.precision(.fractionLength(1))))",
                              systemImage: "star.fill")
                            .foregroundStyle(Color.star)
                    }
                    Spacer()
                    NavigationLink {
                        MealDetailView(meal: meal)
                    } label: {
                        Label("Journal", systemImage: "chevron.right")
                            .labelStyle(.titleAndIcon)
                    }
                }
            }
            .font(.subheadline)
            .padding()
            .glassEffect(in: .rect(cornerRadius: 24))
        case .plan(let plan):
            Label {
                Text("Planned for \(plan.date.formatted(.dateTime.weekday(.wide).day().month().hour().minute()))")
            } icon: {
                Image(systemName: "calendar")
            }
            .font(.subheadline)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .glassEffect(in: .rect(cornerRadius: 24))
        }
    }
}

/// Yours on the right in dark red, friends' on the left in grey with their name above.
struct ChatBubble: View {
    let item: DishChat.Item

    var body: some View {
        VStack(alignment: item.isMine ? .trailing : .leading, spacing: 3) {
            if !item.isMine {
                Text(item.author).font(.caption).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 4) {
                if let stars = item.stars { StarsLabel(stars: stars) }
                if !item.text.isEmpty { Text(item.text) }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .foregroundStyle(item.isMine ? Mode.friends.onAccent : Color.primary)
            .background(item.isMine ? AnyShapeStyle(Mode.friends.color) : AnyShapeStyle(Color.paintCard),
                        in: .rect(cornerRadius: 18))
        }
        .frame(maxWidth: .infinity, alignment: item.isMine ? .trailing : .leading)
        .padding(item.isMine ? .leading : .trailing, 48)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        var parts = [item.isMine ? "You" : item.author]
        if let stars = item.stars { parts.append("\(stars) of 5 stars") }
        if !item.text.isEmpty { parts.append(item.text) }
        return parts.joined(separator: ", ")
    }
}

/// The People page: friends and their latest ratings, as before.
struct PeopleList: View {
    @Binding var isAdding: Bool
    @Environment(\.modelContext) private var context
    @Query(sort: \FriendRating.date, order: .reverse) private var ratings: [FriendRating]

    private var friends: [FriendSummary] { FriendSummary.make(from: ratings) }

    var body: some View {
        List {
            Group {
                if !friends.isEmpty {
                    Section("Friends") {
                        ForEach(friends) { friend in
                            NavigationLink {
                                FriendDetailView(name: friend.name)
                            } label: {
                                FriendRow(friend: friend)
                            }
                        }
                    }
                    Section("Latest ratings") {
                        ForEach(ratings.prefix(10)) { rating in
                            RatingRow(rating: rating, showFriend: true)
                        }
                        .onDelete { offsets in
                            for index in offsets { context.delete(ratings[index]) }
                        }
                    }
                }
            }
            .listRowBackground(Color.paintCard)
        }
        .overlay {
            if ratings.isEmpty {
                ContentUnavailableView {
                    Label("No ratings yet", systemImage: Mode.friends.symbol)
                } description: {
                    Text("Cook for friends, share a meal from your Journal, and write down what they thought.")
                } actions: {
                    Button("Add a rating") { isAdding = true }
                        .buttonStyle(.glassProminent)
                        .foregroundStyle(Mode.friends.onAccent)
                }
            }
        }
    }
}

struct FriendRow: View {
    let friend: FriendSummary

    var body: some View {
        HStack(spacing: 12) {
            Text(String(friend.name.first ?? "?").uppercased())
                .font(.headline)
                .foregroundStyle(Mode.friends.onAccent)
                .frame(width: 40, height: 40)
                .background(Mode.friends.color, in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(friend.name).font(.headline)
                Text("^[\(friend.count) rating](inflect: true)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            StarsLabel(stars: Int(friend.averageStars.rounded()))
        }
        .accessibilityElement(children: .combine)
    }
}

struct RatingRow: View {
    let rating: FriendRating
    var showFriend = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(showFriend ? rating.friend : (rating.meal?.title ?? "A meal"))
                    .font(.subheadline.bold())
                Spacer()
                StarsLabel(stars: rating.stars)
            }
            if showFriend, let meal = rating.meal {
                Text(meal.title).font(.caption).foregroundStyle(.secondary)
            }
            if !rating.comment.isEmpty {
                Text(rating.comment)
            }
            Text(rating.date, format: .dateTime.day().month())
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

struct FriendDetailView: View {
    let name: String
    @Query(sort: \FriendRating.date, order: .reverse) private var ratings: [FriendRating]

    private var theirRatings: [FriendRating] {
        ratings.filter { $0.friend.trimmingCharacters(in: .whitespaces).caseInsensitiveCompare(name) == .orderedSame }
    }

    var body: some View {
        List(theirRatings) { RatingRow(rating: $0).listRowBackground(Color.paintCard) }
            .paintedList(.friends)
            .navigationTitle(name)
    }
}

/// Sheet to write down what a friend thought of a meal.
struct AddRatingView: View {
    var meal: Meal?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \Meal.date, order: .reverse) private var meals: [Meal]
    @Query private var ratings: [FriendRating]
    @State private var friend = ""
    @State private var stars = 0
    @State private var comment = ""
    @State private var pickedMeal: Meal?

    private var knownFriends: [String] { FriendSummary.make(from: ratings).map(\.name).sorted() }
    private var canSave: Bool { !friend.trimmingCharacters(in: .whitespaces).isEmpty && stars > 0 }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section("Friend") {
                        TextField("Name", text: $friend, prompt: Text("Name").foregroundStyle(Color.inkSecondary))
                            .textContentType(.name)
                        if !knownFriends.isEmpty {
                            Menu("Pick a friend") {
                                ForEach(knownFriends, id: \.self) { name in
                                    Button(name) { friend = name }
                                }
                            }
                        }
                    }
                    Section("Meal") {
                        Picker("Meal", selection: $pickedMeal) {
                            Text("None").tag(Meal?.none)
                            ForEach(meals) { Text($0.title).tag(Optional($0)) }
                        }
                    }
                    Section("Their rating") {
                        StarPicker(stars: $stars)
                        TextField("What did they say?", text: $comment, prompt: Text("What did they say?").foregroundStyle(Color.inkSecondary), axis: .vertical)
                            .lineLimit(2...5)
                    }
                }
                .listRowBackground(Color.paintCard)
            }
            .paintedList(.friends)
            .navigationTitle("Add rating")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(!canSave)
                }
            }
            .onAppear { if pickedMeal == nil { pickedMeal = meal } }
        }
    }

    private func save() {
        context.insert(FriendRating(friend: friend.trimmingCharacters(in: .whitespaces), stars: stars,
                                    comment: comment.trimmingCharacters(in: .whitespacesAndNewlines),
                                    meal: pickedMeal))
        dismiss()
    }
}

#Preview {
    let container = try! ModelContainer(for: Meal.self, ProjectMessage.self, PantryItem.self, ShoppingItem.self,
                                        configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    SampleData.insert(into: container.mainContext)
    return NavigationStack { FriendsView() }
        .modelContainer(container)
}
