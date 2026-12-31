//
//  JournalView.swift
//  MyApp
//

import SwiftUI
import SwiftData
import PhotosUI

/// Journal tab with two pages: Today (polaroids of today's meals) and History (calendar).
struct JournalView: View {
    enum Page: String, CaseIterable { case today = "Today", history = "History" }

    @State private var page = Page.today
    @State private var isAdding = false
    @State private var isPlanning = false

    var body: some View {
        Group {
            switch page {
            case .today: JournalTodayView { isAdding = true }
            case .history: JournalHistoryView()
            }
        }
        .navigationTitle("Journal")
        .safeAreaBar(edge: .top) {
            Picker("Page", selection: $page) {
                ForEach(Page.allCases, id: \.self) { Text($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu("Add", systemImage: "plus") {
                    Button("New entry", systemImage: "square.and.pencil") { isAdding = true }
                    Button("Plan a meal", systemImage: "calendar.badge.plus") { isPlanning = true }
                }
            }
        }
        .sheet(isPresented: $isAdding) { AddMealView() }
        .sheet(isPresented: $isPlanning) {
            PlanMealView(date: JournalCalendar.dinnerTime(on: .now))
        }
    }
}

/// Sheet to write a journal entry by hand, for meals not cooked with Chef.
struct AddMealView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var title = ""
    @State private var date: Date
    @State private var stars = 0
    @State private var feedback = ""
    @State private var stepsText = ""
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var photo: Data?

    /// Opens the form for a given day (today by default, or a day picked in History).
    init(date: Date = .now) {
        _date = State(initialValue: min(date, .now))
    }

    private var canSave: Bool { !title.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section("Meal") {
                    TextField("What did you cook?", text: $title)
                    DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: .date)
                }
                Section {
                    if photo != nil {
                        MealThumbnail(photo: photo)
                            .frame(height: 180)
                            .frame(maxWidth: .infinity)
                            .clipShape(.rect(cornerRadius: 12))
                            .listRowInsets(EdgeInsets())
                    }
                    PhotosPicker(selection: $pickedPhoto, matching: .images) {
                        Label(photo == nil ? "Add photo" : "Change photo", systemImage: "photo")
                    }
                }
                Section("How was it?") {
                    StarPicker(stars: $stars)
                    TextField("Notes, thoughts, next time…", text: $feedback, axis: .vertical)
                        .lineLimit(3...8)
                }
                Section {
                    TextField("One step per line (optional)", text: $stepsText, axis: .vertical)
                        .lineLimit(2...8)
                } header: {
                    Text("Steps")
                } footer: {
                    Text("Write how you made it, so you can cook it again.")
                }
            }
            .navigationTitle("New entry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(!canSave)
                }
            }
            .task(id: pickedPhoto) {
                guard let pickedPhoto,
                      let data = try? await pickedPhoto.loadTransferable(type: Data.self) else { return }
                photo = PhotoTools.downscaledJPEG(data)
            }
        }
    }

    private func save() {
        let meal = Meal.finished(title: title.trimmingCharacters(in: .whitespaces),
                                 steps: CookPlan.fromLines(stepsText).steps,
                                 stars: stars, feedback: feedback, answers: [:], date: date)
        meal.photo = photo
        context.insert(meal)
        dismiss()
    }
}

/// Meal photo, or a placeholder when there is none.
struct MealThumbnail: View {
    let photo: Data?

    var body: some View {
        if let photo, let image = UIImage(data: photo) {
            Image(uiImage: image).resizable().scaledToFill()
                .accessibilityLabel("Meal photo")
        } else {
            Rectangle()
                .fill(Mode.journal.color.opacity(0.15))
                .overlay { Image(systemName: "fork.knife").foregroundStyle(Mode.journal.color) }
                .accessibilityHidden(true)
        }
    }
}

struct MealDetailView: View {
    @Bindable var meal: Meal
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var isAddingRating = false
    @State private var isConfirmingDelete = false

    var body: some View {
        Form {
            Section {
                MealThumbnail(photo: meal.photo)
                    .frame(height: 220)
                    .frame(maxWidth: .infinity)
                    .clipShape(.rect(cornerRadius: 16))
                    .listRowInsets(EdgeInsets())
                PhotosPicker(selection: $pickedPhoto, matching: .images) {
                    Label(meal.photo == nil ? "Add photo" : "Change photo", systemImage: "photo")
                }
            }

            Section("Rating") {
                StarPicker(stars: $meal.stars)
                TextField("Notes for next time", text: $meal.feedback, axis: .vertical)
                    .lineLimit(2...5)
            }

            if !meal.steps.isEmpty {
                Section("Steps") {
                    ForEach(Array(meal.steps.enumerated()), id: \.offset) { index, step in
                        StepRow(number: index + 1, step: step)
                    }
                }
            }

            if !meal.senseNotes.isEmpty {
                Section("What you noticed") {
                    ForEach(meal.senseNotes, id: \.self) { note in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(note.question).font(.subheadline.bold())
                            Text(note.answer).foregroundStyle(.secondary)
                        }
                    }
                }
            }

            if !meal.ratings.isEmpty {
                Section("Friends") {
                    ForEach(meal.ratings) { rating in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(rating.friend).font(.subheadline.bold())
                                Spacer()
                                StarsLabel(stars: rating.stars)
                            }
                            if !rating.comment.isEmpty {
                                Text(rating.comment).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            Section {
                Button("Delete entry", systemImage: "trash", role: .destructive) { isConfirmingDelete = true }
            }
        }
        .confirmationDialog("Delete \(meal.title)?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                context.delete(meal)
                dismiss()
            }
        } message: {
            Text("The photo, notes and friends' ratings are deleted too.")
        }
        .scrollContentBackground(.hidden)
        .background { LiquidBackground(color: Mode.journal.color) }
        .navigationTitle(meal.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                ShareLink(item: "I cooked \(meal.title) with Chef! How many stars out of 5 would you give it?") {
                    Label("Ask a friend", systemImage: "square.and.arrow.up")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Add friend's rating", systemImage: "person.badge.plus") { isAddingRating = true }
            }
        }
        .sheet(isPresented: $isAddingRating) { AddRatingView(meal: meal) }
        .task(id: pickedPhoto) {
            guard let pickedPhoto,
                  let data = try? await pickedPhoto.loadTransferable(type: Data.self) else { return }
            meal.photo = PhotoTools.downscaledJPEG(data)
        }
    }
}

#Preview {
    let container = try! ModelContainer(for: Meal.self, PantryItem.self, ShoppingItem.self,
                                        configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    SampleData.insert(into: container.mainContext)
    return NavigationStack { JournalView() }
        .modelContainer(container)
}
