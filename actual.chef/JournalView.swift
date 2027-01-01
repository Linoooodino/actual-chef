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
        // Small title: a large title jumped under the pinned picker when the tab came back.
        .navigationBarTitleDisplayMode(.inline)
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
                Menu {
                    Button("New entry", systemImage: "square.and.pencil") { isAdding = true }
                    Button("Plan a meal", systemImage: "calendar.badge.plus") { isPlanning = true }
                } label: {
                    Label("Add", systemImage: "plus")
                        .foregroundStyle(Mode.journal.color)     // the system draws it green otherwise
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
                Group {
                    Section("Meal") {
                        TextField("What did you cook?", text: $title, prompt: Text("What did you cook?").foregroundStyle(Color.inkSecondary))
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
                        TextField("Notes, thoughts, next time…", text: $feedback, prompt: Text("Notes, thoughts, next time…").foregroundStyle(Color.inkSecondary), axis: .vertical)
                            .lineLimit(3...8)
                    }
                    Section {
                        TextField("One step per line (optional)", text: $stepsText, prompt: Text("One step per line (optional)").foregroundStyle(Color.inkSecondary), axis: .vertical)
                            .lineLimit(2...8)
                    } header: {
                        Text("Steps")
                    } footer: {
                        Text("Write how you made it, so you can cook it again.")
                    }
                }
                .listRowBackground(Color.paintCard)
            }
            .paintedList(.journal)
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
    @State private var isEditing = false

    var body: some View {
        Form {
            Group {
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
                    TextField("Notes for next time", text: $meal.feedback, prompt: Text("Notes for next time").foregroundStyle(Color.inkSecondary), axis: .vertical)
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
            .listRowBackground(Color.paintCard)
        }
        .paintedList(.journal)
        .confirmationDialog("Delete \(meal.title)?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                context.delete(meal)
                dismiss()
            }
        } message: {
            Text("The photo, notes and friends' ratings are deleted too.")
        }
        .navigationTitle(meal.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Edit", systemImage: "pencil") { isEditing = true }
            }
            ToolbarItem(placement: .primaryAction) {
                // Opens this dish's chat, where you send it through Messages and add their answers.
                NavigationLink {
                    DishChatView(dish: .meal(meal))
                } label: {
                    Label("Ask a friend", systemImage: "bubble.left.and.bubble.right")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Add friend's rating", systemImage: "person.badge.plus") { isAddingRating = true }
            }
        }
        .sheet(isPresented: $isAddingRating) { AddRatingView(meal: meal) }
        .sheet(isPresented: $isEditing) { EditMealView(meal: meal) }
        .task(id: pickedPhoto) {
            guard let pickedPhoto,
                  let data = try? await pickedPhoto.loadTransferable(type: Data.self) else { return }
            meal.photo = PhotoTools.downscaledJPEG(data)
        }
    }
}

/// Change everything about an entry: name, date, photo, rating, steps, what you noticed and friends' ratings.
/// Works on a copy, so Cancel leaves the entry as it was.
struct EditMealView: View {
    let meal: Meal

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var allRatings: [FriendRating]

    private struct StepDraft: Identifiable { let id = UUID(); var step: PlanStep }
    private struct NoteDraft: Identifiable { let id = UUID(); var note: SenseNote }
    private struct RatingDraft: Identifiable {
        let id = UUID()
        var original: FriendRating?
        var friend: String
        var stars: Int
        var comment: String
        var date: Date
    }

    @State private var title: String
    @State private var date: Date
    @State private var photo: Data?
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var stars: Int
    @State private var feedback: String
    @State private var steps: [StepDraft]
    @State private var notes: [NoteDraft]
    @State private var ratings: [RatingDraft]

    init(meal: Meal) {
        self.meal = meal
        _title = State(initialValue: meal.title)
        _date = State(initialValue: meal.date)
        _photo = State(initialValue: meal.photo)
        _stars = State(initialValue: meal.stars)
        _feedback = State(initialValue: meal.feedback)
        _steps = State(initialValue: meal.steps.map { StepDraft(step: $0) })
        _notes = State(initialValue: meal.senseNotes.map { NoteDraft(note: $0) })
        _ratings = State(initialValue: meal.ratings.sorted { $0.date < $1.date }.map {
            RatingDraft(original: $0, friend: $0.friend, stars: $0.stars, comment: $0.comment, date: $0.date)
        })
    }

    private var canSave: Bool { !title.trimmingCharacters(in: .whitespaces).isEmpty }
    private var knownFriends: [String] { Set(allRatings.map(\.friend)).sorted() }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section("Meal") {
                        TextField("What did you cook?", text: $title, prompt: Text("What did you cook?").foregroundStyle(Color.inkSecondary))
                        DatePicker("Date", selection: $date, displayedComponents: [.date, .hourAndMinute])
                    }

                    Section("Photo") {
                        if photo != nil {
                            MealThumbnail(photo: photo)
                                .frame(height: 160)
                                .frame(maxWidth: .infinity)
                                .clipShape(.rect(cornerRadius: 12))
                                .listRowInsets(EdgeInsets())
                        }
                        PhotosPicker(selection: $pickedPhoto, matching: .images) {
                            Label(photo == nil ? "Add photo" : "Change photo", systemImage: "photo")
                        }
                        if photo != nil {
                            Button("Remove photo", systemImage: "trash", role: .destructive) { photo = nil }
                        }
                    }

                    Section("How was it?") {
                        StarPicker(stars: $stars)
                        TextField("Notes for next time", text: $feedback, prompt: Text("Notes for next time").foregroundStyle(Color.inkSecondary), axis: .vertical)
                            .lineLimit(2...6)
                    }

                    Section {
                        ForEach($steps) { $draft in
                            VStack(alignment: .leading, spacing: 8) {
                                TextField("Step", text: $draft.step.text, prompt: Text("Step").foregroundStyle(Color.inkSecondary), axis: .vertical)
                                    .font(.body.weight(.semibold))
                                Stepper(draft.step.minutes == 0 ? "No timer" : "Timer: \(draft.step.minutes) min",
                                        value: $draft.step.minutes, in: 0...240)
                                    .font(.subheadline)
                                TextField("Sense check (optional), e.g. Does it smell nutty?",
                                          text: $draft.step.senseQuestion, axis: .vertical)
                                    .font(.subheadline)
                            }
                            .padding(.vertical, 4)
                        }
                        .onDelete { steps.remove(atOffsets: $0) }
                        .onMove { steps.move(fromOffsets: $0, toOffset: $1) }
                        Button("Add step", systemImage: "plus") { steps.append(StepDraft(step: PlanStep(text: ""))) }
                    } header: {
                        Text("Steps")
                    } footer: {
                        Text("Swipe left to delete a step. Touch and hold to move it.")
                    }

                    if !notes.isEmpty {
                        Section("What you noticed") {
                            ForEach($notes) { $draft in
                                VStack(alignment: .leading, spacing: 4) {
                                    TextField("Question", text: $draft.note.question, prompt: Text("Question").foregroundStyle(Color.inkSecondary)).font(.subheadline.bold())
                                    TextField("What you noticed", text: $draft.note.answer, prompt: Text("What you noticed").foregroundStyle(Color.inkSecondary), axis: .vertical)
                                }
                            }
                            .onDelete { notes.remove(atOffsets: $0) }
                        }
                    }

                    Section {
                        ForEach($ratings) { $draft in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    TextField("Friend's name", text: $draft.friend, prompt: Text("Friend's name").foregroundStyle(Color.inkSecondary))
                                        .font(.body.weight(.semibold))
                                        .textContentType(.name)
                                    if !knownFriends.isEmpty {
                                        Menu("Pick", systemImage: "person.crop.circle") {
                                            ForEach(knownFriends, id: \.self) { name in Button(name) { draft.friend = name } }
                                        }
                                        .labelStyle(.iconOnly)
                                    }
                                }
                                StarPicker(stars: $draft.stars)
                                TextField("What did they say?", text: $draft.comment, prompt: Text("What did they say?").foregroundStyle(Color.inkSecondary), axis: .vertical)
                                    .font(.subheadline)
                                DatePicker("Rated on", selection: $draft.date, displayedComponents: .date)
                                    .font(.subheadline)
                            }
                            .padding(.vertical, 4)
                        }
                        .onDelete { ratings.remove(atOffsets: $0) }
                        Button("Add a friend's rating", systemImage: "person.badge.plus") {
                            ratings.append(RatingDraft(original: nil, friend: "", stars: 0, comment: "", date: .now))
                        }
                    } header: {
                        Text("Friends")
                    } footer: {
                        Text("Swipe left to delete a rating.")
                    }
                }
                .listRowBackground(Color.paintCard)
            }
            .paintedList(.journal)
            .navigationTitle("Edit entry")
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
        meal.title = title.trimmingCharacters(in: .whitespaces)
        meal.date = date
        meal.photo = photo
        meal.stars = stars
        meal.feedback = feedback
        meal.steps = steps.map(\.step).filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
        meal.senseNotes = notes.map(\.note).filter { !$0.answer.trimmingCharacters(in: .whitespaces).isEmpty }

        // Ratings: deleted ones go, changed ones are updated, new ones are added.
        let kept = Set(ratings.compactMap { $0.original?.persistentModelID })
        for rating in meal.ratings where !kept.contains(rating.persistentModelID) { context.delete(rating) }
        for draft in ratings {
            let name = draft.friend.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else {
                if let original = draft.original { context.delete(original) }
                continue
            }
            let rating = draft.original ?? FriendRating(friend: name, stars: draft.stars, meal: meal)
            if draft.original == nil { context.insert(rating) }
            rating.friend = name
            rating.stars = max(0, min(5, draft.stars))
            rating.comment = draft.comment
            rating.date = draft.date
        }
        dismiss()
    }
}

#Preview("Edit entry") {
    let container = try! ModelContainer(for: Meal.self, ProjectMessage.self, PantryItem.self, ShoppingItem.self,
                                        configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    SampleData.insert(into: container.mainContext)
    let meal = try! container.mainContext.fetch(FetchDescriptor<Meal>()).first!
    return EditMealView(meal: meal).modelContainer(container)
}

#Preview {
    let container = try! ModelContainer(for: Meal.self, ProjectMessage.self, PantryItem.self, ShoppingItem.self,
                                        configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    SampleData.insert(into: container.mainContext)
    return NavigationStack { JournalView() }
        .modelContainer(container)
}
