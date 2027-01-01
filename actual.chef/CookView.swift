//
//  CookView.swift
//  MyApp
//

import SwiftUI
import SwiftData
import UserNotifications
import AlarmKit

/// Cook tab: talk (or type) through what you're cooking, Chef turns it into steps, then cook step by step.
struct CookView: View {
    @AppStorage("level") private var level = "Home cook"
    @AppStorage("chefName") private var name = ""
    @Query private var pantry: [PantryItem]
    @Query private var shoppingItems: [ShoppingItem]
    @Environment(\.modelContext) private var context
    /// Groceries the current plan needs (from the AI, or spotted in what was said).
    @State private var ingredients: [String] = []
    @State private var addedCount: Int?
    @State private var listener = VoiceListener()
    @State private var notes = ""
    @State private var title = ""
    @State private var steps: [PlanStep] = []
    @State private var isPlanning = false
    @State private var errorMessage: String?
    @State private var isCooking = false
    @State private var isTyping = false
    /// Chef's answer after you talk: shown under the orb and spoken aloud.
    @State private var reply: String?
    @AppStorage("voice") private var voice = "female"
    @AppStorage("coaching") private var coaching = "Hints"
    /// "" automatic, "en" or "de": the language the Sous chef listens in.
    @AppStorage("listenLanguage") private var listenLanguage = ""
    @FocusState private var notesFocused: Bool
    @Query private var gadgets: [Gadget]
    @Query(sort: \ProjectPlan.date) private var plans: [ProjectPlan]
    /// Meals in the Journal, so dishes logged for today show up above the screen too.
    @Query(sort: \Meal.date) private var meals: [Meal]
    /// The Sous chef's conversation, so follow-up questions make sense.
    @State private var sousChef = SousChef()
    /// True while the Sous chef thinks about what you said.
    @State private var isThinking = false
    /// The music for this dish. Lives here so the music button (top right) and the plan share it.
    @State private var maker = MixMaker()
    @State private var showsMusic = false
    /// A planned dish whose saved playlist is open.
    @State private var playlistPlan: ProjectPlan?
    /// Opens on the main screen; today's dishes sit above it.
    @State private var scrollPosition = ScrollPosition(id: CookScroll.main, anchor: .top)
    /// Today's drawer is open (swiped up from the bottom of Cook).
    @State private var showsToday = false
    /// How far your finger has moved the drawer while dragging it, in points.
    @State private var todayDrag: CGFloat = 0
    /// The drawer's measured height, so it knows how far it has to travel.
    @State private var drawerHeight: CGFloat = 300
    /// Height of today's list inside the drawer, so the card hugs it.
    @State private var todayListHeight: CGFloat = 120
    @State private var calendarStore = CalendarStore()
    /// Set in the Journal: show the iPhone Calendar's events too.
    @AppStorage("showCalendarEvents") private var showCalendarEvents = false

    private var aiReason: String? { ChefAI.unavailableReason }
    private var hasNotes: Bool { !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var firstName: String { name.trimmingCharacters(in: .whitespaces) }

    /// Food that goes off soonest first, so the chips nudge you to use it up.
    private var pantrySuggestions: [PantryItem] {
        pantry.sorted { ($0.bestBy ?? .distantFuture) < ($1.bestBy ?? .distantFuture) }.prefix(8).map { $0 }
    }

    var body: some View {
        ScrollView {
          VStack(spacing: 0) {
            VStack(spacing: 28) {
                if let aiReason { AIUnavailableBanner(reason: aiReason) }


                header

                MicOrb(isListening: listener.isListening, isPreparing: listener.isPreparing,
                       isThinking: isPlanning || isThinking, level: listener.level) {
                    Task { await toggleListening() }
                }
                .disabled(isPlanning || isThinking)

                if let reply {
                    ChefReplyBubble(text: reply)
                        .id(reply)
                        .transition(.blurReplace)
                }

                if let message = listener.errorMessage ?? errorMessage {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(Color.paintWarn)
                        .multilineTextAlignment(.center)
                }

                if listener.isListening || hasNotes || isTyping {
                    notesCard
                } else {
                    HStack {
                        Button("Type instead", systemImage: "keyboard") {
                            isTyping = true
                            notesFocused = true
                        }
                        languageMenu
                    }
                    .buttonStyle(.glass)
                }

                if !pantrySuggestions.isEmpty && steps.isEmpty { pantryChips }

                if !steps.isEmpty {
                    planCard
                    missingCard
                }
            }
            .frame(maxWidth: .infinity)     // full width even when there's little to show
            .padding()
            .padding(.bottom, 20)
            .id(CookScroll.main)
          }
          .scrollTargetLayout()
        }
        .scrollPosition($scrollPosition)
        .task {
            // Today's events from the iPhone Calendar, if you turned them on in the Journal.
            if showCalendarEvents { calendarStore.load(month: .now) }
        }
        .scrollDismissesKeyboard(.interactively)
        .overlay {
            if listener.isListening {
                ListeningGlow(level: listener.level).transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.4), value: listener.isListening)
        .animation(.snappy, value: reply)
        .navigationTitle("Cook")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // The music for this dish, always in the same place.
            ToolbarItem(placement: .topBarTrailing) {
                Button { showsMusic = true } label: {
                    // The same beige as the mic and the chef badge.
                    Image(systemName: maker.mix.isEmpty ? "music.note" : "music.note.list")
                        .foregroundStyle(Mode.cook.color)
                }
                .accessibilityLabel("Music")
                    .accessibilityHint(maker.mix.isEmpty ? "Make a playlist for your dish" : "Your playlist is ready")
            }
        }
        .sheet(isPresented: $showsMusic) {
            NavigationStack {
                ScrollView {
                    MusicSection(maker: maker, dish: title.isEmpty ? notes : title,
                                 stepMinutes: steps.map(\.minutes).reduce(0, +))
                        .padding()
                }
                .navigationTitle("Music")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done", role: .close) { showsMusic = false }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $playlistPlan) { SavedPlaylistView(plan: $0) }
        .safeAreaBar(edge: .bottom) {
            VStack(spacing: 0) {
                if !steps.isEmpty {
                    Button("Start cooking", systemImage: "flame") { isCooking = true }
                        .buttonStyle(.glassProminent)
                        .foregroundStyle(Mode.cook.onAccent)
                        .controlSize(.large)
                        .padding([.horizontal, .top])
                }
                todayHandle
            }
        }
        // Cook eases back and darkens while today's card is up.
        .scaleEffect(1 - 0.04 * todayProgress, anchor: .top)
        .overlay {
            ZStack {
                todayDimming
                todayDrawer
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: showsToday)
        .fullScreenCover(isPresented: $isCooking) {
            CookingSessionView(title: title, steps: steps) {
                // Clear the plan once the meal is saved to the journal.
                notes = ""; steps = []; title = ""; isTyping = false
            }
        }
        // Leaving the tab pauses listening; what you said so far stays.
        .onDisappear { Task { await pauseAndKeep() } }
    }

    // MARK: Parts

    private var header: some View {
        VStack(spacing: 6) {
            Text(firstName.isEmpty ? "What are we cooking, Chef?" : "What are we cooking, Chef \(firstName)?")
                .font(.largeTitle.bold())
                .fontDesign(.rounded)
            Text(isPlanning || isThinking ? "Thinking…"
                 : listener.isListening ? "Ask me anything, or tell me the dish and how you'd make it. Tap to pause."
                 : hasNotes ? "Tap the mic to keep talking."
                 : "Tap the mic and talk me through it.")
                .foregroundStyle(.secondary)
                .contentTransition(.opacity)
        }
        .multilineTextAlignment(.center)
        .padding(.top, 8)
    }

    /// What was said or typed. Editable, so you can fix words the mic got wrong.
    private var notesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if listener.isListening {
                // Live words while talking: settled text in full colour, the current guess faded.
                let settled = [notes, listener.finalText].filter { !$0.isEmpty }.joined(separator: " ")
                let live = Text(listener.liveText).foregroundStyle(.secondary)
                Text("\(settled.isEmpty ? "" : settled + " ")\(live)")
                    .font(.title3)
                    .frame(maxWidth: .infinity, minHeight: 60, alignment: .topLeading)
                    .animation(.default, value: listener.transcript)
                    .accessibilityLabel(listener.transcript.isEmpty ? "Listening" : listener.transcript)
            } else {
                TextField("Pasta with tomatoes, garlic and basil for two…", text: $notes, prompt: Text("Pasta with tomatoes, garlic and basil for two…").foregroundStyle(Color.inkSecondary), axis: .vertical)
                    .font(.title3)
                    .lineLimit(2...8)
                    .focused($notesFocused)
            }

            HStack {
                Button("Clear", systemImage: "xmark") {
                    notes = ""; steps = []; title = ""; errorMessage = nil; ingredients = []; addedCount = nil
                    listener.reset()
                    isTyping = false
                    reply = nil
                    sousChef.reset()
                    maker.mix = []
                }
                .labelStyle(.iconOnly)
                .disabled(listener.isListening || isPlanning)
                Spacer()
                Button {
                    Task {
                        await makePlan(language: listener.languageCode)
                        // A real plan gets music that fits the dish.
                        if steps.count >= 3, maker.mix.isEmpty { await makeDishMix(language: listener.languageCode) }
                    }
                } label: {
                    HStack {
                        if isPlanning { ProgressView() } else { Image(systemName: "sparkles") }
                        Text(steps.isEmpty ? "Make a plan" : "Plan again")
                    }
                }
                .buttonStyle(.glassProminent)
                .foregroundStyle(Mode.cook.onAccent)
                .disabled(!hasNotes || isPlanning || isThinking || listener.isListening)
            }
        }
        .padding()
        .glassEffect(in: .rect(cornerRadius: 24))
    }

    private var pantryChips: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Cook with what you have")
                .font(.headline)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(pantrySuggestions) { item in
                        Button("\(item.icon) \(item.name)") { use(item.name) }
                            .buttonStyle(.glass)
                            .accessibilityHint("Adds \(item.name) to what you're cooking")
                    }
                }
                .padding(.vertical, 4)
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The language the Sous chef listens in: automatic, English or Deutsch.
    private var languageMenu: some View {
        Menu {
            Picker("Sous chef listens in", selection: $listenLanguage) {
                ForEach(ListenLanguage.choices, id: \.id) { Text($0.name).tag($0.id) }
            }
        } label: {
            Label(listenLanguage.isEmpty ? "Auto" : ListenLanguage.name(of: listenLanguage), systemImage: "globe")
        }
        .accessibilityLabel("Language")
        .accessibilityValue(listenLanguage.isEmpty ? "Automatic" : ListenLanguage.name(of: listenLanguage))
    }

    /// The Journal's dishes planned for today: the main source.
    private var todaysPlans: [ProjectPlan] { plans.filter { Calendar.current.isDateInToday($0.date) } }

    /// Today's events from the iPhone Calendar (only when turned on in the Journal), minus ones already planned.
    private var todaysEvents: [CalendarEvent] {
        guard showCalendarEvents else { return [] }
        let planned = Set((todaysPlans.map(\.title) + todaysMeals.map(\.title)).map { $0.lowercased() })
        return (calendarStore.eventsByDay[Calendar.current.startOfDay(for: .now)] ?? [])
            .filter { !planned.contains($0.title.lowercased()) }
    }

    /// Meals saved in the Journal for today (not plans), minus ones that are also planned.
    private var todaysMeals: [Meal] {
        let planned = Set(todaysPlans.map { $0.title.lowercased() })
        return meals.filter { Calendar.current.isDateInToday($0.date) && !planned.contains($0.title.lowercased()) }
    }

    private var hasToday: Bool { !todaysPlans.isEmpty || !todaysMeals.isEmpty || !todaysEvents.isEmpty }

    /// "Focaccia, Blueberry Pancakes": everything on today.
    private var todayNames: String {
        (todaysPlans.map(\.title) + todaysMeals.map(\.title) + todaysEvents.map(\.title)).joined(separator: ", ")
    }

    /// Today's drawer. Closed, only the "Today: …" pill shows at the bottom of Cook. Swipe it up and a solid
    /// card rises with your finger from the bottom edge; let go and it springs open or shut, depending on
    /// how far and how fast you swiped. Drag anywhere on the card to close it again.
    /// Where the card is: 0 = hidden below, grows as it rises. Pulled higher than open it only gives
    /// a little, like rubber.
    private var todayOffset: CGFloat {
        let hidden = drawerHeight + 24
        let raw = (showsToday ? 0 : hidden) + todayDrag
        return raw < 0 ? raw * 0.12 : min(raw, hidden)
    }

    /// 0 closed … 1 open; drives the darkening and the card together, so they always move as one.
    private var todayProgress: CGFloat { min(1, max(0, 1 - todayOffset / (drawerHeight + 24))) }

    /// Darkens all of Cook behind the card. Tapping anywhere outside the card closes it.
    @ViewBuilder private var todayDimming: some View {
        if todayProgress > 0 {
            Color.black.opacity(0.5 * todayProgress)
                .ignoresSafeArea()
                .contentShape(.rect)
                // One gesture for both: a short touch is a tap and closes; a swipe drags the card.
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            if abs(value.translation.height) > 8 { todayDrag = max(0, value.translation.height) }
                        }
                        .onEnded { value in
                            let moved = abs(value.translation.width) + abs(value.translation.height)
                            if moved < 12 || value.predictedEndTranslation.height > (drawerHeight + 24) * 0.3 {
                                setToday(false)
                            } else {
                                setToday(true)
                            }
                        }
                )
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel("Close today")
        }
    }

    private var todayDrawer: some View {
        let offset = todayOffset
        let progress = todayProgress

        return ZStack(alignment: .bottom) {
            todayPanel
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { drawerHeight = $0 }
                .offset(y: offset)
                .opacity(progress > 0 ? 1 : 0)
                .allowsHitTesting(showsToday)
                .gesture(todayDragGesture)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        // The card slides in from the bottom edge of Cook, never over the tab bar.
        .clipped()
    }

    /// The card follows your finger; a short flick is enough to open or close it.
    private var todayDragGesture: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { todayDrag = $0.translation.height }
            .onEnded { value in
                let flick = value.predictedEndTranslation.height
                let travel = drawerHeight + 24
                setToday(showsToday ? flick < travel * 0.3 : flick < -travel * 0.15)
            }
    }

    private func setToday(_ open: Bool) {
        withAnimation(.smooth(duration: 0.42, extraBounce: 0.08)) {
            showsToday = open
            todayDrag = 0
        }
    }

    /// Closed: a glass pill at the bottom of Cook. The whole strip around it can be swiped or tapped.
    private var todayHandle: some View {
        HStack(spacing: 8) {
            Image(systemName: "chevron.compact.up").font(.title3)
            Text(todayNames.isEmpty ? "Today: nothing planned" : "Today: \(todayNames)")
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .glassEffect(.regular.interactive(), in: .capsule)
        .padding(.horizontal)
        .frame(maxWidth: .infinity, minHeight: TodayDrawer.handleHeight)
        .contentShape(.rect)
        .gesture(todayDragGesture)
        .onTapGesture { setToday(true) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(todayNames.isEmpty ? "Today: nothing planned" : "Today: \(todayNames)")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Opens today's dishes. You can also swipe up.")
        .accessibilityAction { setToday(true) }
    }

    /// Open: a solid card sized to what's on today (scrolls only if there's a lot).
    private var todayPanel: some View {
        VStack(alignment: .leading, spacing: 4) {
            Capsule()
                .fill(Color.inkSecondary)
                .frame(width: 40, height: 5)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .accessibilityHidden(true)
            HStack(alignment: .firstTextBaseline) {
                Text("Today").font(.title2.bold()).fontDesign(.rounded)
                Spacer()
                Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide))
                    .font(.subheadline)
                    .foregroundStyle(Color.inkSecondary)
                    .lineLimit(1)
            }
            .padding(.horizontal)
            .contentShape(.rect)
            .onTapGesture { setToday(false) }
            .accessibilityAddTraits(.isHeader)
            .accessibilityAction(named: "Close") { setToday(false) }
            // As tall as today's list, scrolling only when it's longer than about half the screen.
            ScrollView {
                todaySection
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { todayListHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(todayListHeight, 440))
        }
        .padding(.top, 4)
        .frame(maxWidth: .infinity, alignment: .top)
        .background {
            // Clean: the plain wall colour, no kintsugi seams or brush texture.
            RoundedRectangle(cornerRadius: 32)
                .fill(Mode.cook.wall)
                .shadow(color: .black.opacity(0.35), radius: 18, y: -2)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 32).strokeBorder(.white.opacity(0.12)).accessibilityHidden(true)
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
    }

    /// Pull down: the dishes planned for today, each with the playlist you already made.
    /// Always there (even on empty days), so pulling down always shows something.
    private var todaySection: some View {
            VStack(alignment: .leading, spacing: 12) {
                if !hasToday {
                    Text("Nothing planned for today. Plan a dish in the Journal and it shows up here.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .glassEffect(in: .rect(cornerRadius: 20))
                }
                ForEach(todaysPlans) { plan in
                    TodayPlanCard(plan: plan, onCook: { load(plan) }, onPlaylist: { playlistPlan = plan })
                }
                ForEach(todaysMeals) { meal in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(meal.title).font(.headline)
                            Text("In your Journal today").font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Cook this", systemImage: "flame") { load(meal) }
                            .buttonStyle(.glass)
                    }
                    .padding()
                    .glassEffect(in: .rect(cornerRadius: 20))
                }
                if !todaysEvents.isEmpty {
                    Text("From your calendar").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    ForEach(todaysEvents) { event in
                        HStack {
                            Circle().fill(event.color).frame(width: 10, height: 10).accessibilityHidden(true)
                            VStack(alignment: .leading) {
                                Text(event.title).font(.headline)
                                if !event.isAllDay {
                                    Text(event.start, style: .time).font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Button("Cook this", systemImage: "flame") { load(eventTitle: event.title) }
                                .buttonStyle(.glass)
                        }
                        .padding()
                        .glassEffect(in: .rect(cornerRadius: 20))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
    }

    /// A Journal meal from today goes into Cook with its steps.
    private func load(_ meal: Meal) {
        withAnimation(.snappy) {
            title = meal.title
            notes = meal.title
            steps = meal.steps
            ingredients = RecipeIngredients.mentioned(in: ([meal.title] + meal.steps.map(\.text)).joined(separator: " "))
            addedCount = nil
            reply = nil
            scrollPosition.scrollTo(id: CookScroll.main, anchor: .top)
            showsToday = false
        }
        if meal.steps.isEmpty { Task { await makePlan(language: listener.languageCode) } }
    }

    /// A calendar event becomes the dish: the Sous chef writes the steps.
    private func load(eventTitle: String) {
        withAnimation(.snappy) {
            title = eventTitle
            notes = eventTitle
            steps = []
            reply = nil
            scrollPosition.scrollTo(id: CookScroll.main, anchor: .top)
            showsToday = false
        }
        Task { await makePlan(language: listener.languageCode) }
    }

    /// Puts a planned dish into Cook, so you can start cooking it (and ask the Sous chef about it).
    private func load(_ plan: ProjectPlan) {
        withAnimation(.snappy) {
            title = plan.title
            notes = plan.title
            steps = plan.steps
            ingredients = RecipeIngredients.mentioned(in: ([plan.title] + plan.steps.map(\.text)).joined(separator: " "))
            addedCount = nil
            reply = nil
            scrollPosition.scrollTo(id: CookScroll.main, anchor: .top)
            showsToday = false
        }
        // Nothing planned step by step yet: let the Sous chef write the steps.
        if plan.steps.isEmpty { Task { await makePlan(language: listener.languageCode) } }
    }

    private var planCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(title).font(.title2.bold())
                Spacer()
                Text("\(steps.count) steps").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                StepRow(number: index + 1, step: step)
                if index < steps.count - 1 { Divider() }
            }
        }
        .padding()
        .glassEffect(in: .rect(cornerRadius: 24))
        .transition(.blurReplace)
    }

    private var missing: [String] {
        RecipeIngredients.missing(ingredients, pantry: pantry.map(\.name),
                                  onList: shoppingItems.filter { !$0.done }.map(\.name))
    }

    /// "You're missing 4 things" with a one-tap add to the shopping list.
    @ViewBuilder private var missingCard: some View {
        if let addedCount {
            Label("Added \(addedCount) to your shopping list", systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Mode.shop.color)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if !missing.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(missing.count == 1 ? "You're missing 1 thing" : "You're missing \(missing.count) things")
                    .font(.headline)
                Text(missing.map { "\(GroceryCatalog.emoji(for: $0)) \($0)" }.joined(separator: "   "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button("Add to shopping list", systemImage: "cart.badge.plus") {
                    let names = missing
                    for name in names {
                        ShoppingActions.add(name, amount: "", existing: shoppingItems, in: context)
                    }
                    withAnimation(.snappy) { addedCount = names.count }
                }
                .buttonStyle(.glassProminent)
                .tint(Mode.shop.color)
                .foregroundStyle(Mode.shop.onAccent)
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(in: .rect(cornerRadius: 24))
        }
    }

    // MARK: Actions

    private func toggleListening() async {
        notesFocused = false
        if listener.isListening {
            // Pausing: the words move into the notes, then the Sous chef reacts.
            await listener.stop()
            let said = listener.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
            listener.reset()
            guard !said.isEmpty else {
                if !hasNotes { answer(ChefReply.didntCatch) }
                return
            }
            await talk(said)
        } else {
            errorMessage = nil
            reply = nil
            Speaker.shared.stop()           // don't talk over you
            await listener.start(language: listenLanguage)
        }
    }

    /// Stops listening without asking the Sous chef, and keeps every word (e.g. when leaving the tab).
    private func pauseAndKeep() async {
        guard listener.isListening else { return }
        await listener.stop()
        let said = listener.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        listener.reset()
        if !said.isEmpty { keep(said) }
    }

    /// Adds what was said to the notes, so pausing and coming back never loses anything.
    private func keep(_ said: String) {
        notes = hasNotes ? notes.trimmingCharacters(in: .whitespacesAndNewlines) + " " + said : said
    }

    /// The Sous chef answers a question, or reacts to the plan. Once the plan is thought through,
    /// it makes the steps and picks music that fits the dish.
    private func talk(_ said: String) async {
        let language = listener.languageCode
        isThinking = true
        let turn = await sousChef.respond(to: said, chefName: firstName, level: level,
                                          pantry: pantry.map(\.name), gadgets: gadgets.map(\.name),
                                          language: language)
        isThinking = false
        guard let turn else {
            // Without Apple Intelligence the words are kept and the Chef makes the plan with the button.
            keep(said)
            answer(ChefReply.kept(language: language), language: language)
            return
        }
        // Questions don't belong in the plan; everything else does.
        if turn.kind != "question" { keep(said) }
        if turn.kind == "plan", turn.planIsThoughtOut {
            await makePlan(language: language)
            answer(turn.reply, language: language)
            await makeDishMix(dish: turn.dish, language: language)
        } else {
            answer(turn.reply, language: language)
        }
    }

    /// Music that fits the dish (ragù → Italian classics), then the Sous chef says where to find it.
    private func makeDishMix(dish: String = "", language: String) async {
        let name = dish.isEmpty ? title : dish
        // The notes help too: "a slow stew" says more than the title.
        await maker.make(dish: [name, notes].filter { !$0.isEmpty }.joined(separator: ". "),
                         stepMinutes: steps.map(\.minutes).reduce(0, +), pickedGenre: nil,
                         savedGenres: UserDefaults.standard.string(forKey: "genres") ?? "")
        guard !maker.mix.isEmpty, let genre = maker.brief.genres.first else { return }
        answer(SousChefLine.music(genre: genre, dish: name, language: language), language: language, adding: true)
    }

    /// Shows the Sous chef's answer and says it out loud, unless coaching is set to "Quiet".
    /// With `adding`, it's said after the current sentence instead of replacing it.
    private func answer(_ text: String, language: String = "", adding: Bool = false) {
        reply = adding ? [reply, text].compactMap { $0 }.joined(separator: " ") : text
        if coaching != "Quiet" { Speaker.shared.say(text, voice: voice, language: language, interrupt: !adding) }
    }

    private func use(_ food: String) {
        isTyping = true
        notes = hasNotes ? notes.trimmingCharacters(in: .whitespaces) + ", " + food : "Something with " + food
    }

    private func makePlan(language: String = "en") async {
        notesFocused = false
        isPlanning = true
        errorMessage = nil
        defer { isPlanning = false }
        if aiReason == nil {
            do {
                let draft = try await ChefAI.plan(from: notes, level: level, language: language)
                withAnimation(.snappy) {
                    title = draft.title
                    steps = CookPlan.steps(from: draft.steps)
                    ingredients = draft.ingredients.isEmpty ? RecipeIngredients.mentioned(in: notes) : draft.ingredients
                    addedCount = nil
                }
                return
            } catch {
                // The raw system error is not helpful to show; keep it in the console for debugging.
                print("ChefAI.plan failed:", error)
                errorMessage = "Chef's AI couldn't help this time, so your own words became the steps."
            }
        }
        // Without the AI: typed lines become steps, spoken sentences ("…then…") become steps.
        let plan = notes.contains("\n") ? CookPlan.fromLines(notes) : CookPlan.fromSpeech(notes)
        withAnimation(.snappy) {
            (title, steps) = plan
            ingredients = RecipeIngredients.mentioned(in: notes)
            addedCount = nil
        }
    }
}

/// One dish planned for today, under the Cook screen: cook it now or open its playlist.
struct TodayPlanCard: View {
    let plan: ProjectPlan
    let onCook: () -> Void
    let onPlaylist: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(plan.title).font(.title3.bold())
                Spacer()
                if !plan.steps.isEmpty {
                    Text(plan.steps.count == 1 ? "1 step" : "\(plan.steps.count) steps")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            if !plan.cookedWith.isEmpty {
                Label("With \(plan.cookedWith.joined(separator: ", "))", systemImage: "person.2")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            HStack {
                Button("Cook this", systemImage: "flame", action: onCook)
                    .buttonStyle(.glassProminent)
                    .foregroundStyle(Mode.cook.onAccent)
                Spacer()
                if plan.playlistQueries.isEmpty {
                    Text("No playlist yet").font(.footnote).foregroundStyle(.secondary)
                } else {
                    Button(action: onPlaylist) {
                        Label(plan.playlistQueries.count == 1 ? "1 song" : "\(plan.playlistQueries.count) songs",
                              systemImage: "music.note.list")
                    }
                    .buttonStyle(.glass)
                    .accessibilityLabel("Playlist, \(plan.playlistQueries.count) songs on \(plan.platform)")
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(in: .rect(cornerRadius: 24))
    }
}

/// The big microphone button, a bit like Siri: a soft coloured aura breathes with your voice while
/// Chef listens, and slowly swirls while Chef thinks.
struct MicOrb: View {
    let isListening: Bool
    let isPreparing: Bool
    var isThinking = false
    /// How loud you're talking, 0…1.
    var level: Double = 0
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric private var size = 150

    private var isActive: Bool { isListening || isThinking }

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Mode.cook.color.opacity(0.75), Mode.cook.color],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .shadow(color: Mode.cook.color.opacity(isActive ? 0.6 : 0.35), radius: isActive ? 26 : 16, y: 8)
                    // Grows a little with your voice.
                    .frame(width: size, height: size)
                    .scaleEffect(isListening ? 1.04 + level * 0.12 : 1)
                    .animation(.smooth(duration: 0.12), value: level)
                if isPreparing {
                    ProgressView().tint(Mode.cook.onAccent).controlSize(.large)
                } else {
                    Image(systemName: isThinking ? "sparkles" : isListening ? "stop.fill" : "mic.fill")
                        .font(.system(size: size * 0.32, weight: .semibold))
                        .foregroundStyle(Mode.cook.onAccent)
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.pulse, isActive: isThinking && !reduceMotion)
                }
            }
            .frame(width: size, height: size)
            .background {
                if isActive {
                    VoiceAura(level: isListening ? level : 0.25, isThinking: isThinking)
                        .frame(width: size * 1.6, height: size * 1.6)
                        .transition(.opacity.combined(with: .scale(scale: 0.8)))
                }
            }
            .padding(size * 0.3)        // room for the aura
            .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .animation(.spring(duration: 0.5), value: isListening)
        .animation(.spring(duration: 0.5), value: isThinking)
        // A soft "start" tap when Chef begins listening, a "stop" tap when it ends.
        .sensoryFeedback(trigger: isListening) { _, listening in listening ? .start : .stop }
        .accessibilityLabel(isThinking ? "Chef is planning" : isListening ? "Stop listening" : "Talk to Chef")
        .accessibilityHint(isListening ? "Chef makes a plan from what you said" : "Tell Chef what you want to cook")
    }
}

/// Around the mic: a brass halo and rings that ripple out faster and wider the louder you talk.
/// While Chef thinks, two gold arcs circle the orb instead.
struct VoiceAura: View {
    let level: Double
    var isThinking = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var brass: Color { Color(uiColor: UIColor(chefHex: ChefTheme.brass)) }

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            GeometryReader { geometry in
                let side = min(geometry.size.width, geometry.size.height)
                ZStack {
                    // The halo breathes with your voice.
                    Circle()
                        .fill(brass)
                        .frame(width: side * 0.72, height: side * 0.72)
                        .blur(radius: side * 0.08)
                        .scaleEffect(1 + level * 0.3)
                        .opacity(0.5 + level * 0.5)
                    if isThinking {
                        ForEach(0..<2) { arc in
                            Circle()
                                .trim(from: 0, to: 0.22)
                                .stroke(LinearGradient(colors: [brass, Mode.cook.color], startPoint: .leading,
                                                       endPoint: .trailing),
                                        style: StrokeStyle(lineWidth: 5, lineCap: .round))
                                .frame(width: side * 0.78, height: side * 0.78)
                                .rotationEffect(.degrees(time * 220 + Double(arc) * 180))
                        }
                    } else {
                        ForEach(0..<3) { ring in
                            // Each ring grows and fades, a third of a cycle apart; louder = faster and wider.
                            let phase = (time * (0.6 + level) + Double(ring) / 3).truncatingRemainder(dividingBy: 1)
                            Circle()
                                .stroke(Mode.cook.color.opacity(0.7 * (1 - phase)), lineWidth: 2 + level * 4)
                                .frame(width: side * 0.66, height: side * 0.66)
                                .scaleEffect(1 + phase * (0.25 + level * 0.3))
                        }
                    }
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
            }
        }
        .animation(.smooth(duration: 0.15), value: level)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A soft glow around the edge of the screen while Chef listens, like Siri. It brightens as you talk.
struct ListeningGlow: View {
    let level: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let turn = context.date.timeIntervalSinceReferenceDate * 40
            let brass = Color(uiColor: UIColor(chefHex: ChefTheme.brass))
            let gradient = AngularGradient(
                colors: [Mode.cook.color, brass, Mode.friends.color, Mode.shop.color, brass, Mode.cook.color],
                center: .center, angle: .degrees(reduceMotion ? 0 : turn))
            ZStack {
                RoundedRectangle(cornerRadius: 56, style: .continuous)
                    .strokeBorder(gradient, lineWidth: 10 + level * 18)
                    .blur(radius: 18 + level * 10)
                RoundedRectangle(cornerRadius: 56, style: .continuous)
                    .strokeBorder(gradient, lineWidth: 2 + level * 3)
                    .blur(radius: 2)
            }
            .saturation(2)
            .opacity(0.5 + level * 0.5)
        }
        .animation(.smooth(duration: 0.15), value: level)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// What Chef said back, in a small glass bubble under the orb.
struct ChefReplyBubble: View {
    let text: String

    var body: some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: "waveform").foregroundStyle(.tint)
        }
        .font(.callout)
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .glassEffect(in: .rect(cornerRadius: 18))
        .accessibilityLabel("Chef says: \(text)")
    }
}

struct StepRow: View {
    let number: Int
    let step: PlanStep

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(number)")
                .font(.headline)
                .foregroundStyle(.tint)
                .frame(minWidth: 20)
            VStack(alignment: .leading, spacing: 4) {
                Text(step.text)
                HStack(spacing: 12) {
                    if step.minutes > 0 {
                        Label("\(step.minutes) min", systemImage: "timer")
                    }
                    if !step.senseQuestion.isEmpty {
                        Label("Check", systemImage: "eye")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Full-screen, one step at a time, with timer, spoken steps and sense checks.
struct CookingSessionView: View {
    let title: String
    let steps: [PlanStep]
    var onSaved: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @AppStorage("voice") private var voice = "female"
    @AppStorage("coaching") private var coaching = "Hints"
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var index = 0
    /// Running timers by step, so moving to another step doesn't cancel one.
    @State private var timers: [Int: Date] = [:]
    /// The iPhone timer behind each step's timer, so Stop also stops it there.
    @State private var timerHandles: [Int: CookTimerAlarm.Handle] = [:]
    @State private var answers: [Int: String] = [:]
    @State private var finished = false
    @State private var stars = 0
    @State private var feedback = ""
    @State private var listener = VoiceListener()
    @State private var handsFree = false

    private var step: PlanStep { steps[index] }
    private var timerEnd: Date? { timers[index] }
    @AppStorage("genres") private var genres = ""
    /// Prep, Cook and Eat music from your genres.
    private var musicPhases: [PlaylistPhase] { PlaylistPhase.fallback(genres: genres) }

    var body: some View {
        NavigationStack {
            Group {
                if finished { finishForm } else { stepScreen }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { PaintedWall(mode: .cook) }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
                if !finished {
                    ToolbarItem(placement: .primaryAction) {
                        MusicMenu(phases: musicPhases)
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button(handsFree ? "Hands-free on" : "Hands-free off",
                               systemImage: handsFree ? "waveform.circle.fill" : "waveform.circle") {
                            Task { await toggleHandsFree() }
                        }
                        .symbolEffect(.variableColor.iterative, isActive: handsFree && listener.isListening)
                        .accessibilityHint("Say next, back, repeat or start timer")
                    }
                }
            }
        }
        .tint(Mode.cook.color)
        .onChange(of: index, initial: true) {
            if coaching != "Quiet" { Speaker.shared.say(step.text, voice: voice) }
            listener.reset(skipCurrentPhrase: true)
        }
        .onChange(of: listener.transcript) { handleVoice() }
        .task { await followSystemTimers() }
        .onChange(of: finished) { if finished { Task { await stopHandsFree() } } }
        .onDisappear {
            Task { await listener.stop() }
            // Leaving cooking stops all its timers and their alarms.
            for handle in timerHandles.values { CookTimerAlarm.cancel(handle) }
        }
    }

    // MARK: Hands-free

    private func toggleHandsFree() async {
        if handsFree { await stopHandsFree(); return }
        await listener.start(language: UserDefaults.standard.string(forKey: "listenLanguage") ?? "")
        handsFree = listener.isListening
    }

    private func stopHandsFree() async {
        handsFree = false
        await listener.stop()
        listener.reset()
    }

    /// Runs a spoken command, then forgets what was heard so it can't fire twice.
    private func handleVoice() {
        guard handsFree, !finished else { return }
        // Chef reading the step aloud shouldn't count as the user talking.
        if Speaker.shared.isSpeaking { listener.reset(skipCurrentPhrase: true); return }
        guard let command = VoiceCommand.parse(listener.transcript) else { return }
        listener.reset(skipCurrentPhrase: true)
        switch command {
        case .next:
            if index == steps.count - 1 { finished = true } else { index += 1 }
        case .back:
            if index > 0 { index -= 1 }
        case .repeatStep:
            Speaker.shared.say(step.text, voice: voice)
        case .startTimer:
            if step.minutes > 0, timerEnd == nil {
                startTimer()
                Speaker.shared.say(step.minutes == 1 ? "Timer set for 1 minute." : "Timer set for \(step.minutes) minutes.",
                                   voice: voice)
            }
        }
    }

    private var stepScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if handsFree { handsFreeBanner }
                otherTimers
                ProgressView(value: Double(index + 1), total: Double(steps.count))
                Text("Step \(index + 1) of \(steps.count)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(step.text)
                    .font(.title.bold())
                    .fixedSize(horizontal: false, vertical: true)

                if step.minutes > 0 { timerView }

                if !step.senseQuestion.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(step.senseQuestion, systemImage: "eye")
                            .font(.headline)
                        TextField("What do you notice?", text: answerBinding)
                            .textFieldStyle(.roundedBorder)
                    }
                }

            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .safeAreaBar(edge: .bottom) {
            HStack {
                Button("Back", systemImage: "chevron.left") { index -= 1 }
                    .buttonStyle(.glass)
                    .disabled(index == 0)
                Spacer()
                Button {
                    if index == steps.count - 1 { finished = true } else { index += 1 }
                } label: {
                    // Icon after the text, so the arrow points forward.
                    HStack {
                        Text(index == steps.count - 1 ? "Finish" : "Next")
                        Image(systemName: index == steps.count - 1 ? "checkmark" : "chevron.right")
                    }
                }
                .buttonStyle(.glassProminent)
                .foregroundStyle(Mode.cook.onAccent)
            }
            .controlSize(.large)
            .padding()
        }
    }

    private var handsFreeBanner: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label {
                Text("Listening for “next”, “back”, “repeat” or “start timer”")
            } icon: {
                // Fills up as you talk, so you can see Chef hears you.
                Image(systemName: "waveform", variableValue: max(listener.level, 0.15))
            }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tint)
            if !listener.transcript.isEmpty {
                Text(listener.transcript)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.head)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }

    private var timerView: some View {
        // Stack vertically at very large text sizes so the time never gets cut off.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout())
        return layout {
            if let timerEnd {
                // Redraw every second while the timer runs.
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let left = max(0, Int(timerEnd.timeIntervalSince(context.date).rounded(.up)))
                    Label(left == 0 ? "Time's up!" : String(format: "%d:%02d", left / 60, left % 60),
                          systemImage: left == 0 ? "bell.fill" : "timer")
                        .font(.largeTitle.monospacedDigit())
                        .foregroundStyle(left == 0 ? Color.paintWarn : Color.primary)
                }
                Spacer()
                Button("Stop") { stopTimer(step: index) }
            } else {
                Button("Start \(step.minutes) min timer", systemImage: "timer") { startTimer() }
                    .buttonStyle(.glass)
            }
        }
    }

    /// Timers still running for other steps, so you can see them while you carry on.
    @ViewBuilder private var otherTimers: some View {
        let others = timers.filter { $0.key != index }.sorted { $0.value < $1.value }
        if !others.isEmpty {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(others, id: \.key) { step, end in
                        let left = max(0, Int(end.timeIntervalSince(context.date).rounded(.up)))
                        HStack {
                            Label(left == 0 ? "Step \(step + 1): time's up!"
                                            : "Step \(step + 1): " + String(format: "%d:%02d", left / 60, left % 60),
                                  systemImage: left == 0 ? "bell.fill" : "timer")
                                .font(.subheadline.monospacedDigit().weight(.semibold))
                                .foregroundStyle(left == 0 ? Color.paintWarn : Color.primary)
                            Spacer()
                            Button("Stop") { stopTimer(step: step) }.font(.subheadline)
                        }
                    }
                }
                .padding(12)
                .glassEffect(in: .rect(cornerRadius: 16))
            }
        }
    }

    private func startTimer() {
        let minutes = step.minutes
        timers[index] = Date.now.addingTimeInterval(Double(minutes) * 60)
        let metadata = CookTimerMetadata(step: index + 1, task: step.text, dish: title)
        let number = index
        Task {
            let handle = await CookTimerAlarm.start(metadata, seconds: Double(minutes) * 60)
            // Stopped again while we were asking the system? Then don't keep it running.
            if timers[number] == nil { CookTimerAlarm.cancel(handle) } else { timerHandles[number] = handle }
        }
    }

    private func stopTimer(step: Int) {
        timers[step] = nil
        if let handle = timerHandles.removeValue(forKey: step) { CookTimerAlarm.cancel(handle) }
    }

    /// When a timer is stopped on the Lock Screen or in the Dynamic Island, stop it here too.
    private func followSystemTimers() async {
        for await alarms in AlarmManager.shared.alarmUpdates {
            let running = Set(alarms.map(\.id))
            for (step, handle) in timerHandles {
                if case .system(let id) = handle, !running.contains(id) {
                    timers[step] = nil
                    timerHandles[step] = nil
                }
            }
        }
    }

    private var answerBinding: Binding<String> {
        Binding(get: { answers[index] ?? "" }, set: { answers[index] = $0 })
    }

    private var finishForm: some View {
        Form {
            Group {
                Section("How did it turn out?") {
                    StarPicker(stars: $stars)
                    TextField("Notes for next time", text: $feedback, prompt: Text("Notes for next time").foregroundStyle(Color.inkSecondary), axis: .vertical)
                        .lineLimit(2...5)
                }
                Section {
                    Button("Save to Journal", systemImage: "book", action: save)
                }
            }
            .listRowBackground(Color.paintCard)
        }
        .scrollContentBackground(.hidden)       // the cooking screen's wall shows through
    }

    private func save() {
        context.insert(Meal.finished(title: title, steps: steps, stars: stars,
                                     feedback: feedback, answers: answers))
        onSaved()
        dismiss()
    }
}

/// Music suggestions for prepping, cooking and eating, opened in Spotify or Apple Music.
struct MusicSection: View {
    /// Shared with the Cook screen, so the Sous chef's mix shows up here.
    let maker: MixMaker
    let dish: String
    /// Total minutes of the steps; the mix lasts this long plus 30 minutes for eating.
    var stepMinutes: Int = 0
    @AppStorage("genres") private var genres = ""
    @AppStorage("musicPlatform") private var platform = MusicPlatform.spotify.rawValue
    @Environment(\.openURL) private var openURL
    /// A genre you picked yourself; nil lets Chef choose from your genres.
    @State private var pickedGenre: String?
    @State private var playMessage: String?

    private var selectedPlatform: MusicPlatform { MusicPlatform(rawValue: platform) ?? .spotify }
    private var myGenres: [String] {
        let mine = genres.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }
        return mine.isEmpty ? allGenres : mine
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Music", systemImage: "music.note").font(.headline)
                Spacer()
                Picker("Play on", selection: $platform) {
                    ForEach(MusicPlatform.allCases) { Text($0.rawValue).tag($0.rawValue) }
                }
            }
            HStack {
                Menu {
                    Button(ChefAI.unavailableReason == nil ? "Let Chef choose" : "From my genres") { pickedGenre = nil }
                    Divider()
                    ForEach(myGenres, id: \.self) { genre in Button(genre) { pickedGenre = genre } }
                } label: {
                    Label(pickedGenre ?? maker.brief.genres.first ?? "Your genres", systemImage: "music.quarternote.3")
                }
                .buttonStyle(.glass)
                Spacer()
                Button {
                    Task { await maker.make(dish: dish, stepMinutes: stepMinutes, pickedGenre: pickedGenre,
                                            savedGenres: genres) }
                } label: {
                    HStack {
                        Label(maker.mix.isEmpty ? "Make a mix" : "New mix", systemImage: "shuffle")
                        if maker.isWorking { ProgressView() }
                    }
                }
                .buttonStyle(.glass)
                .disabled(maker.isWorking)
            }
            if let message = maker.message ?? playMessage {
                Text(message).font(.footnote).foregroundStyle(Color.paintWarn)
            }
            if !maker.mix.isEmpty {
                HStack {
                    Text(maker.totalText).font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    if selectedPlatform == .appleMusic {
                        Button("Play in Music", systemImage: "play.fill") {
                            Task { playMessage = await AppleMusicPlayer.play(maker.mix.map(\.song)) }
                        }
                        .buttonStyle(.glassProminent)
                        .foregroundStyle(Mode.cook.onAccent)
                    }
                }
                ForEach(maker.phases) { phase in
                    let songs = maker.mix.filter { $0.phase == phase.name }
                    if !songs.isEmpty {
                        Label("\(phase.name) · \(phase.mood.rawValue)", systemImage: phase.symbol)
                            .font(.subheadline.weight(.semibold))
                            .padding(.top, 4)
                        ForEach(songs) { item in songRow(item) }
                    }
                }
                Text("Songs from Apple's music search. Tap a song to open it in \(selectedPlatform.rawValue).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(in: .rect(cornerRadius: 24))
    }

    private func songRow(_ item: MixSong) -> some View {
        HStack {
            Button {
                if let url = link(for: item.song) { openURL(url) }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.song.title).lineLimit(1).foregroundStyle(Color.primary)
                    Text("\(item.song.artist) · \(MixRules.durationText(seconds: item.song.seconds))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens in \(selectedPlatform.rawValue)")
            Button("Swap", systemImage: "arrow.triangle.2.circlepath") { withAnimation { maker.swap(item) } }
                .labelStyle(.iconOnly)
                .accessibilityLabel("Swap \(item.song.title)")
        }
    }

    /// Apple Music opens the exact song; Spotify and YouTube Music search for it.
    private func link(for song: Song) -> URL? {
        if selectedPlatform == .appleMusic, let store = song.storeURL, let url = URL(string: store) { return url }
        return selectedPlatform.searchURL(for: "\(song.title) \(song.artist)")
    }
}

#Preview("Cook") {
    NavigationStack { CookView() }
        .modelContainer(for: [Meal.self, ProjectMessage.self, PantryItem.self, ShoppingItem.self], inMemory: true)
}

#Preview("Cooking session") {
    CookingSessionView(title: "Tomato Pasta", steps: [
        PlanStep(text: "Fry the garlic in olive oil", minutes: 2,
                 senseQuestion: "Does the garlic smell nutty?"),
        PlanStep(text: "Add the tomatoes"),
    ])
    .modelContainer(for: [Meal.self, ProjectMessage.self], inMemory: true)
}

/// Runs cooking timers on the iPhone's own timer (AlarmKit): it counts down on the Lock Screen and in the
/// Dynamic Island under the step's name, and rings even in silent mode. If Chef isn't allowed to set
/// timers, a normal notification with sound is used instead.
enum CookTimerAlarm {
    enum Handle: Equatable {
        case system(UUID)
        case notification(String)
    }

    static func start(_ metadata: CookTimerMetadata, seconds: TimeInterval) async -> Handle {
        if let id = await startSystemTimer(metadata, seconds: seconds) { return .system(id) }
        return await startNotification(metadata, seconds: seconds)
    }

    static func cancel(_ handle: Handle) {
        switch handle {
        case .system(let id): try? AlarmManager.shared.cancel(id: id)
        case .notification(let id):
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
        }
    }

    private static func startSystemTimer(_ metadata: CookTimerMetadata, seconds: TimeInterval) async -> UUID? {
        let manager = AlarmManager.shared
        do {
            // Asks "Allow Chef to set alarms and timers?" the first time.
            if manager.authorizationState != .authorized {
                guard try await manager.requestAuthorization() == .authorized else { return nil }
            }
            let presentation = AlarmPresentation(
                alert: AlarmPresentation.Alert(title: "\(metadata.label)"),
                countdown: AlarmPresentation.Countdown(title: "\(metadata.label)"),
                paused: AlarmPresentation.Paused(
                    title: "\(metadata.label)",
                    resumeButton: AlarmButton(text: "Resume", textColor: .white, systemImageName: "play.fill")))
            let attributes = AlarmAttributes(presentation: presentation, metadata: metadata, tintColor: Mode.cook.color)
            let id = UUID()
            _ = try await manager.schedule(id: id, configuration: .timer(duration: seconds, attributes: attributes))
            return id
        } catch {
            print("AlarmKit timer failed:", error)
            return nil
        }
    }

    private static func startNotification(_ metadata: CookTimerMetadata, seconds: TimeInterval) async -> Handle {
        let id = "cook-timer-\(UUID().uuidString)"
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return .notification(id) }
        let content = UNMutableNotificationContent()
        content.title = "Time's up: \(metadata.label)"
        content.body = metadata.dish
        content.sound = .default
        content.userInfo = ["tab": Mode.cook.rawValue]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, seconds), repeats: false)
        try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        return .notification(id)
    }
}

#Preview("Voice: listening and thinking") {
    VStack(spacing: 0) {
        MicOrb(isListening: true, isPreparing: false, level: 0.7) {}
        MicOrb(isListening: false, isPreparing: false, isThinking: true) {}
        ChefReplyBubble(text: ChefReply.planReady(title: "Spaghetti carbonara", steps: 6))
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background { PaintedWall(mode: .cook) }
    .overlay { ListeningGlow(level: 0.7) }
}

/// Places in the Cook screen to scroll to.
enum CookScroll {
    static let main = "main"
}

/// Sizes for today's drawer in Cook.
enum TodayDrawer {
    /// The strip that shows when closed (the "Today: …" handle) and the drawer's header when open.
    static let handleHeight: CGFloat = 64
}
