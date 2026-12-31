//
//  FriendsView.swift
//  MyApp
//

import SwiftUI
import SwiftData

/// Friends tab: who rated your cooking, and how.
struct FriendsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \FriendRating.date, order: .reverse) private var ratings: [FriendRating]
    @State private var isAdding = false

    private var friends: [FriendSummary] { FriendSummary.make(from: ratings) }

    var body: some View {
        List {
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
        .navigationTitle("Friends")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add rating", systemImage: "plus") { isAdding = true }
            }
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
                }
            }
        }
        .sheet(isPresented: $isAdding) { AddRatingView() }
    }
}

struct FriendRow: View {
    let friend: FriendSummary

    var body: some View {
        HStack(spacing: 12) {
            Text(String(friend.name.first ?? "?").uppercased())
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(Mode.friends.color.gradient, in: .circle)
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
        List(theirRatings) { RatingRow(rating: $0) }
            .scrollContentBackground(.hidden)
            .background { LiquidBackground(color: Mode.friends.color) }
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
                Section("Friend") {
                    TextField("Name", text: $friend)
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
                    TextField("What did they say?", text: $comment, axis: .vertical)
                        .lineLimit(2...5)
                }
            }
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
