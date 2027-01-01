//
//  JournalCalendarView.swift
//  MyApp
//
//  Journal "Today" (polaroids) and "History" (calendar of polaroids + planned meals).
//

import SwiftUI
import SwiftData
import EventKit
import EventKitUI

// MARK: - Polaroid

/// A meal as an instant photo: square picture, slim white frame, clean caption.
struct PolaroidView: View {
    let meal: Meal
    /// Small version for calendar cells: just the picture in a thin white frame.
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 0 : 14) {
            // Square picture area; the photo fills it and is cropped.
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { MealThumbnail(photo: meal.photo) }
                .clipShape(.rect(cornerRadius: compact ? 3 : 4))

            if !compact {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(meal.title)
                            .font(.headline)
                            .foregroundStyle(.black)
                            .lineLimit(2)
                        Text(meal.date, format: .dateTime.day().month(.wide).year())
                            .font(.caption)
                            .foregroundStyle(Color(white: 0.4))
                    }
                    Spacer()
                    if meal.stars > 0 { StarsLabel(stars: meal.stars).font(.caption) }
                }
                .padding(.horizontal, 2)
            }
        }
        .padding(compact ? 2 : 10)
        .padding(.bottom, compact ? 2 : 6)
        .background(.white, in: .rect(cornerRadius: compact ? 4 : 8))
        .overlay {
            RoundedRectangle(cornerRadius: compact ? 4 : 8)
                .strokeBorder(.black.opacity(0.06), lineWidth: 1)
        }
        .shadow(color: .black.opacity(compact ? 0.08 : 0.10), radius: compact ? 2 : 12, y: compact ? 1 : 4)
        // A real polaroid is always white, so keep light colours inside it even in dark mode.
        .environment(\.colorScheme, .light)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(compact ? meal.title : "\(meal.title), \(meal.date.formatted(date: .long, time: .omitted))")
        .accessibilityValue(meal.stars > 0 ? "\(meal.stars) of 5 stars" : "")
    }
}

// MARK: - Today

struct JournalTodayView: View {
    var onAdd: () -> Void

    @Query(sort: \Meal.date, order: .reverse) private var meals: [Meal]
    @Query(sort: \ProjectPlan.date) private var plans: [ProjectPlan]
    private var todaysMeals: [Meal] { meals.filter { Calendar.current.isDateInToday($0.date) } }
    private var todaysPlans: [ProjectPlan] { plans.filter { Calendar.current.isDateInToday($0.date) } }

    var body: some View {
        ScrollView {
            VStack(spacing: 32) {
                Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.title2.bold())
                    .frame(maxWidth: .infinity, alignment: .leading)

                if todaysMeals.isEmpty {
                    EmptyPolaroid(action: onAdd)
                } else {
                    ForEach(todaysMeals) { meal in
                        NavigationLink { MealDetailView(meal: meal) } label: {
                            PolaroidView(meal: meal)
                                .frame(maxWidth: 340)
                        }
                        .buttonStyle(.plain)
                    }
                    Button("Add another meal", systemImage: "plus", action: onAdd)
                        .buttonStyle(.glass)
                }

                if !todaysPlans.isEmpty {
                    PlannedList(title: "Planned for today", plans: todaysPlans)
                }
            }
            .padding()
        }
    }
}

/// An empty polaroid frame inviting today's entry.
struct EmptyPolaroid: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color(white: 0.95))
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        VStack(spacing: 10) {
                            Image(systemName: "camera").font(.title)
                            Text("What did you eat today?").font(.headline)
                        }
                        .foregroundStyle(Color(white: 0.45))
                    }
                Text("Tap to add today's meal")
                    .font(.caption)
                    .foregroundStyle(Color(white: 0.4))
                    .padding(.horizontal, 2)
            }
            .padding(10)
            .padding(.bottom, 6)
            .background(.white, in: .rect(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8).strokeBorder(.black.opacity(0.06), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.10), radius: 12, y: 4)
            .environment(\.colorScheme, .light)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: 340)
        .accessibilityLabel("Add today's meal")
    }
}

// MARK: - History

struct JournalHistoryView: View {
    @Query(sort: \Meal.date, order: .reverse) private var meals: [Meal]
    @Query(sort: \ProjectPlan.date) private var plans: [ProjectPlan]
    @State private var month = Date.now
    @State private var selectedDay = Calendar.current.startOfDay(for: .now)
    @State private var isAddingEntry = false
    @State private var isPlanning = false
    @State private var calendarStore = CalendarStore()
    /// Off until the user asks for it, so the permission pop-up only comes when it makes sense.
    @AppStorage("showCalendarEvents") private var showCalendarEvents = false
    @Environment(\.openURL) private var openURL

    private let calendar = Calendar.current
    private var today: Date { calendar.startOfDay(for: .now) }
    private var mealsByDay: [Date: [Meal]] { JournalCalendar.byDay(meals) { $0.date } }
    private var plansByDay: [Date: [ProjectPlan]] { JournalCalendar.byDay(plans) { $0.date } }
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    var body: some View {
        // Computed once per update instead of once per cell.
        let mealsByDay = mealsByDay
        let plansByDay = plansByDay
        let eventsByDay = showCalendarEvents ? calendarStore.eventsByDay : [:]
        let grid = JournalCalendar.monthGrid(for: month)

        ScrollView {
            VStack(spacing: 16) {
                monthHeader

                LazyVGrid(columns: columns, spacing: 4) {
                    // Indexed: "T" (Tue/Thu) and "S" (Sat/Sun) repeat, so the text can't be the ID.
                    let symbols = JournalCalendar.weekdaySymbols()
                    ForEach(symbols.indices, id: \.self) { index in
                        Text(symbols[index])
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                    ForEach(grid.indices, id: \.self) { index in
                        if let day = grid[index] {
                            DayCell(day: day,
                                    meal: mealsByDay[day]?.first,
                                    mealCount: mealsByDay[day]?.count ?? 0,
                                    planCount: plansByDay[day]?.count ?? 0,
                                    eventCount: eventsByDay[day]?.count ?? 0,
                                    isToday: day == today,
                                    isSelected: day == selectedDay) {
                                withAnimation(.snappy) { selectedDay = day }
                            }
                        } else {
                            Color.clear.frame(height: 1)
                        }
                    }
                }

                calendarAccessRow

                DayDetail(day: selectedDay,
                          meals: mealsByDay[selectedDay] ?? [],
                          plans: plansByDay[selectedDay] ?? [],
                          events: eventsByDay[selectedDay] ?? [],
                          isFuture: selectedDay > today,
                          isPast: selectedDay < today,
                          onAdd: { isAddingEntry = true },
                          onPlan: { isPlanning = true })
            }
            .padding()
        }
        .task(id: CalendarTaskID(month: month, show: showCalendarEvents)) {
            guard showCalendarEvents else { return }
            calendarStore.load(month: month)
        }
        .task { await calendarStore.watchChanges() }
        .sheet(isPresented: $isAddingEntry) {
            // Past day: date only; today: now.
            AddMealView(date: selectedDay == today ? .now : JournalCalendar.dinnerTime(on: selectedDay))
        }
        .sheet(isPresented: $isPlanning) {
            PlanMealView(date: JournalCalendar.dinnerTime(on: selectedDay))
        }
    }

    /// Button to turn on Calendar events, or a hint when access was turned off in Settings.
    @ViewBuilder private var calendarAccessRow: some View {
        if !showCalendarEvents {
            Button("Show my Calendar events", systemImage: "calendar") {
                Task {
                    await calendarStore.requestAccess()
                    showCalendarEvents = calendarStore.access == .granted
                    if showCalendarEvents { calendarStore.load(month: month) }
                }
            }
            .buttonStyle(.glass)
            .font(.subheadline)
            .frame(maxWidth: .infinity)
            .accessibilityHint("Asks for access to your Calendar and shows your events in the Journal")
        } else if calendarStore.access == .denied {
            VStack(spacing: 6) {
                Text("Chef can't see your Calendar. You can allow it in Settings.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                HStack {
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                    Button("Hide") { showCalendarEvents = false }
                }
                .buttonStyle(.glass)
                .font(.footnote)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var monthHeader: some View {
        HStack {
            Button("Previous month", systemImage: "chevron.left") { changeMonth(by: -1) }
                .labelStyle(.iconOnly)
            Spacer()
            Text(month, format: .dateTime.month(.wide).year())
                .font(.title3.bold())
                .contentTransition(.numericText())
            Spacer()
            Button("Next month", systemImage: "chevron.right") { changeMonth(by: 1) }
                .labelStyle(.iconOnly)
        }
        .buttonStyle(.glass)
        .overlay(alignment: .bottom) {
            if !calendar.isDate(month, equalTo: .now, toGranularity: .month) {
                Button("Today") {
                    withAnimation(.snappy) { month = .now; selectedDay = today }
                }
                .font(.caption)
                .offset(y: 22)
            }
        }
        .padding(.bottom, 8)
    }

    private func changeMonth(by value: Int) {
        guard let newMonth = calendar.date(byAdding: .month, value: value, to: month) else { return }
        withAnimation(.snappy) {
            month = newMonth
            // Select the 1st of the new month, or today if we're back in the current month.
            selectedDay = calendar.isDate(newMonth, equalTo: .now, toGranularity: .month)
                ? today : calendar.dateInterval(of: .month, for: newMonth)?.start ?? selectedDay
        }
    }
}

/// One day in the month grid: number on top, tiny polaroid or planned marker below.
struct DayCell: View {
    let day: Date
    let meal: Meal?
    let mealCount: Int
    let planCount: Int
    var eventCount = 0
    let isToday: Bool
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Text(day, format: .dateTime.day())
                    .font(.caption.weight(isToday ? .heavy : .regular))
                    .foregroundStyle(isToday ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                    .minimumScaleFactor(0.6)
                ZStack {
                    if let meal {
                        PolaroidView(meal: meal, compact: true)
                            .overlay(alignment: .bottomTrailing) {
                                // More than one meal that day: a small count instead of a messy stack.
                                if mealCount > 1 {
                                    Text("\(mealCount)")
                                        .font(.caption2.bold())
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 4)
                                        .background(.black.opacity(0.6), in: .capsule)
                                        .offset(x: 3, y: 3)
                                }
                            }
                    } else if planCount > 0 {
                        Image(systemName: "calendar.badge.clock")
                            .font(.body)
                            .foregroundStyle(.tint)
                    }
                }
                .frame(height: 38)
                .overlay(alignment: .topTrailing) {
                    // Planned meal on a day that also has a photo: small dot.
                    if meal != nil && planCount > 0 {
                        Circle().fill(.tint).frame(width: 7, height: 7).offset(x: 3, y: -3)
                    }
                }
                // Up to 3 grey dots for Calendar events.
                HStack(spacing: 2) {
                    ForEach(0..<min(eventCount, 3), id: \.self) { _ in
                        Circle().fill(.secondary).frame(width: 4, height: 4)
                    }
                }
                .frame(height: 4)
            }
            .frame(maxWidth: .infinity, minHeight: 58)
            .padding(.vertical, 3)
            .background(isSelected ? AnyShapeStyle(.tint.opacity(0.18)) : AnyShapeStyle(.clear),
                        in: .rect(cornerRadius: 10))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
        .accessibilityValue(summary)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var summary: String {
        var parts: [String] = []
        if isToday { parts.append("Today") }
        if mealCount > 0 { parts.append(mealCount == 1 ? "1 meal" : "\(mealCount) meals") }
        if planCount > 0 { parts.append(planCount == 1 ? "1 planned" : "\(planCount) planned") }
        if eventCount > 0 { parts.append(eventCount == 1 ? "1 Calendar event" : "\(eventCount) Calendar events") }
        return parts.joined(separator: ", ")
    }
}

/// Everything on the selected day: its polaroids, planned meals and actions.
struct DayDetail: View {
    let day: Date
    let meals: [Meal]
    let plans: [ProjectPlan]
    var events: [CalendarEvent] = []
    let isFuture: Bool
    let isPast: Bool
    let onAdd: () -> Void
    let onPlan: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(day, format: .dateTime.weekday(.wide).day().month(.wide))
                .font(.headline)

            if !meals.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 20) {
                        ForEach(meals) { meal in
                            NavigationLink { MealDetailView(meal: meal) } label: {
                                PolaroidView(meal: meal)
                                    .frame(width: 230)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 12)
                    .padding(.horizontal, 6)
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()   // let the shadows show
            } else if plans.isEmpty {
                Text(isFuture ? "Nothing planned yet." : "No meals this day.")
                    .foregroundStyle(.secondary)
            }

            if !plans.isEmpty {
                PlannedList(title: "Planned", plans: plans)
            }

            if !events.isEmpty {
                CalendarEventList(events: events)
            }

            HStack {
                if !isFuture {
                    Button("Add entry", systemImage: "square.and.pencil", action: onAdd)
                }
                if !isPast {
                    Button("Plan a meal", systemImage: "calendar.badge.plus", action: onPlan)
                }
            }
            .buttonStyle(.glass)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Reload Calendar events when the month changes or the user turns them on.
private struct CalendarTaskID: Equatable {
    let month: Date
    let show: Bool
}

// MARK: - Planned meals

struct PlannedList: View {
    let title: String
    let plans: [ProjectPlan]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            ForEach(plans) { PlanCard(plan: $0) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One planned meal with actions: add to Calendar, journal it once cooked, delete.
struct PlanCard: View {
    let plan: ProjectPlan
    @Environment(\.modelContext) private var context
    @State private var isAddingToCalendar = false
    @State private var isChatting = false
    @State private var isShowingPlaylist = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "fork.knife.circle.fill")
                .font(.title)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(plan.title).font(.headline)
                Text(plan.date, format: .dateTime.weekday(.abbreviated).day().month().hour().minute())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Menu("Options", systemImage: "ellipsis.circle") {
                Button("Chat about it", systemImage: "bubble.left.and.bubble.right") { isChatting = true }
                if !plan.playlistQueries.isEmpty {
                    Button("Playlist (\(plan.playlistQueries.count) songs)", systemImage: "music.note.list") {
                        isShowingPlaylist = true
                    }
                }
                Button("Add to Calendar", systemImage: "calendar.badge.plus") { isAddingToCalendar = true }
                if plan.date <= .now {
                    Button("I cooked it – add to Journal", systemImage: "book") { journalIt() }
                }
                Button("Delete", systemImage: "trash", role: .destructive) { context.delete(plan) }
            }
            .labelStyle(.iconOnly)
            .font(.title2)
        }
        .padding(12)
        .background(.regularMaterial, in: .rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
        .navigationDestination(isPresented: $isChatting) { DishChatView(dish: .plan(plan)) }
        .sheet(isPresented: $isShowingPlaylist) { SavedPlaylistView(plan: plan) }
        .sheet(isPresented: $isAddingToCalendar) {
            CalendarEventEditor(title: plan.title, start: plan.date,
                                notes: plan.steps.map(\.text).joined(separator: "\n")) {
                isAddingToCalendar = false
            }
            .ignoresSafeArea()
        }
    }

    /// Turns the plan into a journal entry and removes it from the plan list.
    /// Keeps the chat and who you cooked with: they move to the new journal entry before the plan goes.
    private func journalIt() {
        DishChat.journal(plan, in: context)
    }
}

/// The songs saved with a planned meal. Tapping one searches for it on the saved platform.
struct SavedPlaylistView: View {
    let plan: ProjectPlan
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    private var platform: MusicPlatform { MusicPlatform(rawValue: plan.platform) ?? .spotify }

    var body: some View {
        NavigationStack {
            List {
                Group {
                    ForEach(plan.playlistQueries, id: \.self) { query in
                        Button {
                            if let url = platform.searchURL(for: query.replacingOccurrences(of: " – ", with: " ")) {
                                openURL(url)
                            }
                        } label: {
                            Label(query, systemImage: "music.note").foregroundStyle(Color.primary)
                        }
                        .accessibilityHint("Searches for it in \(platform.rawValue)")
                    }
                }
                .listRowBackground(Color.paintCard)
            }
            .paintedList(.journal)
            .navigationTitle(plan.title)
            .navigationSubtitle("Playlist · \(platform.rawValue)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

/// Sheet to plan a meal for a day, optionally adding it to the Calendar app.
struct PlanMealView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var title = ""
    @State private var date: Date
    @State private var stepsText = ""
    @State private var addToCalendar = true
    @State private var isShowingCalendar = false
    @State private var maker = MixMaker()
    @AppStorage("genres") private var genres = ""
    @AppStorage("musicPlatform") private var platform = MusicPlatform.spotify.rawValue

    init(date: Date) {
        // Planning is for now or later.
        _date = State(initialValue: max(date, .now))
    }

    private var canSave: Bool { !title.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section("Meal") {
                        TextField("What will you cook?", text: $title, prompt: Text("What will you cook?").foregroundStyle(Color.inkSecondary))
                        DatePicker("When", selection: $date, in: Date.now..., displayedComponents: [.date, .hourAndMinute])
                    }
                    Section {
                        TextField("Ingredients or steps (optional)", text: $stepsText, prompt: Text("Ingredients or steps (optional)").foregroundStyle(Color.inkSecondary), axis: .vertical)
                            .lineLimit(2...6)
                    } header: {
                        Text("Notes")
                    } footer: {
                        Text("One per line.")
                    }
                    Section {
                        Button {
                            let minutes = CookPlan.fromLines(stepsText).steps.map(\.minutes).reduce(0, +)
                            Task { await maker.make(dish: trimmedTitle, stepMinutes: minutes, pickedGenre: nil,
                                                    savedGenres: genres) }
                        } label: {
                            HStack {
                                Label(maker.mix.isEmpty ? "Add playlist" : "New mix", systemImage: "music.note.list")
                                if maker.isWorking { Spacer(); ProgressView() }
                            }
                        }
                        .disabled(!canSave || maker.isWorking)
                        if let message = maker.message {
                            Text(message).font(.footnote).foregroundStyle(Color.paintWarn)
                        }
                        if !maker.mix.isEmpty {
                            Text(maker.totalText).foregroundStyle(.secondary)
                            ForEach(maker.mix) { item in
                                Text(item.song.query).font(.footnote).lineLimit(1)
                            }
                        }
                    } header: {
                        Text("Music")
                    } footer: {
                        Text("Real songs from Apple's music search, saved for \(platform).")
                    }
                    Section {
                        Toggle("Add to Calendar", isOn: $addToCalendar)
                    } footer: {
                        Text("Opens the Calendar editor so the meal shows up in your Calendar app with a reminder.")
                    }
                }
                .listRowBackground(Color.paintCard)
            }
            .paintedList(.journal)
            .navigationTitle("Plan a meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(!canSave)
                }
            }
            .sheet(isPresented: $isShowingCalendar) {
                CalendarEventEditor(title: trimmedTitle, start: date, notes: stepsText) {
                    isShowingCalendar = false
                    dismiss()
                }
                .ignoresSafeArea()
            }
        }
    }

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespaces) }

    private func save() {
        let plan = ProjectPlan(title: trimmedTitle, date: date, steps: CookPlan.fromLines(stepsText).steps,
                               platform: platform)
        plan.playlistQueries = maker.mix.map(\.song.query)
        context.insert(plan)
        if addToCalendar { isShowingCalendar = true } else { dismiss() }
    }
}

// MARK: - Calendar

/// Apple's "New Event" editor, prefilled. On iOS 17+ this needs no calendar permission:
/// the editor runs outside the app and the person decides whether to save.
struct CalendarEventEditor: UIViewControllerRepresentable {
    let title: String
    let start: Date
    var notes: String = ""
    let onDone: () -> Void

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let store = EKEventStore()
        let event = EKEvent(eventStore: store)
        event.title = title
        event.startDate = start
        event.endDate = start.addingTimeInterval(60 * 60)
        event.notes = notes.isEmpty ? "Planned in Chef" : notes
        event.addAlarm(EKAlarm(relativeOffset: -60 * 60))   // remind an hour before

        let controller = EKEventEditViewController()
        controller.eventStore = store
        controller.event = event
        controller.editViewDelegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: EKEventEditViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onDone: onDone) }

    final class Coordinator: NSObject, EKEventEditViewDelegate {
        let onDone: () -> Void
        init(onDone: @escaping () -> Void) { self.onDone = onDone }

        func eventEditViewController(_ controller: EKEventEditViewController,
                                     didCompleteWith action: EKEventEditViewAction) {
            onDone()
        }
    }
}

#Preview("Today") {
    let container = try! ModelContainer(for: Meal.self, ProjectMessage.self, ProjectPlan.self, PantryItem.self, ShoppingItem.self,
                                        configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    SampleData.insert(into: container.mainContext)
    return NavigationStack { JournalView() }
        .modelContainer(container)
}

#Preview("History") {
    let container = try! ModelContainer(for: Meal.self, ProjectMessage.self, ProjectPlan.self, PantryItem.self, ShoppingItem.self,
                                        configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    SampleData.insert(into: container.mainContext)
    return NavigationStack { JournalHistoryView() }
        .modelContainer(container)
}
