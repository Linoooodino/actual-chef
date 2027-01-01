//
//  DishChatScreen.swift
//  MyApp
//
//  One dish's chat: read it, write notes or messages, add friends' replies, choose who you cooked with.
//  Chef can't receive messages. Sending goes through Apple's Messages; replies are added by you.
//

import SwiftUI
import SwiftData
import MessageUI
import UniformTypeIdentifiers

struct DishChatView: View {
    let dish: DishChat.Row.Dish

    @Environment(\.modelContext) private var context
    @State private var draft = ""
    @State private var attachPhoto = false
    @State private var outgoing: Outgoing?
    @State private var isAddingReply = false
    @State private var isPickingFriends = false
    @State private var isHandingOver = false
    @FocusState private var draftFocused: Bool

    private var friends: [String] { DishChat.clean(dish.cookedWith) }
    private var isJustYou: Bool { friends.isEmpty }
    private var items: [DishChat.Item] { dish.items }
    private var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || attachPhoto
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                DishChatHeader(dish: dish)
                    .padding(.bottom, 8)
                if items.isEmpty {
                    Text(isJustYou ? "Write notes to yourself about this dish." : "No messages yet.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.top, 24)
                }
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    if DishChat.startsNewDay(items, at: index) {
                        Text(DishChat.dayText(item.date))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.top, 6)
                    }
                    ChatBubble(item: item) {
                        withAnimation { DishChat.delete(item, from: dish, in: context) }
                    }
                }
                let waiting = DishChat.waitingFor(cookedWith: friends, items: items)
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
        .scrollDismissesKeyboard(.interactively)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { PaintedWall(mode: .friends) }
        .foregroundStyle(.primary, Color.inkSecondary)
        .navigationTitle(dish.title)
        .navigationSubtitle(isJustYou ? "Just you" : "with " + friends.joined(separator: ", "))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Cooked with", systemImage: "person.badge.plus") { isPickingFriends = true }
            }
        }
        .safeAreaBar(edge: .bottom) { composer }
        .tint(Mode.friends.color)
        .sheet(isPresented: $isPickingFriends) { CookedWithView(dish: dish) }
        .sheet(isPresented: $isAddingReply) { AddReplyView(dish: dish) }
        .fullScreenCover(isPresented: $isHandingOver) {
            if case .meal(let meal) = dish { HandOverRatingView(meal: meal) }
        }
        .sheet(item: $outgoing) { message in
            MessageComposer(body: message.body, photo: message.photo) { sent in
                // Only what really left the phone becomes a bubble. Cancel keeps your text.
                if sent { save(message.text, photo: message.photo) }
                outgoing = nil
            }
            .ignoresSafeArea()
        }
    }

    // MARK: Writing

    private var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if attachPhoto, let photo = dish.photo {
                HStack {
                    MealThumbnail(photo: photo)
                        .frame(width: 56, height: 56)
                        .clipShape(.rect(cornerRadius: 10))
                    Button("Remove photo", systemImage: "xmark.circle.fill") { attachPhoto = false }
                        .labelStyle(.iconOnly)
                        .foregroundStyle(.secondary)
                }
                .padding(.leading, 52)
            }
            HStack(alignment: .bottom, spacing: 8) {
                Menu("More", systemImage: "plus") {
                    Button("Add their reply", systemImage: "arrowshape.turn.up.left") { isAddingReply = true }
                    if case .meal = dish {
                        Button("Hand over my phone to rate", systemImage: "hand.raised") { isHandingOver = true }
                    }
                    if dish.photo != nil {
                        Button("Send the dish photo", systemImage: "photo") { attachPhoto = true }
                    }
                }
                .labelStyle(.iconOnly)
                .font(.title3)
                .frame(width: 44, height: 44)
                .glassEffect(.regular.interactive(), in: .circle)

                TextField(isJustYou ? "Note about this dish…" : "Message about this dish…", text: $draft,
                          prompt: Text(isJustYou ? "Note about this dish…" : "Message about this dish…")
                            .foregroundStyle(Color.inkSecondary),
                          axis: .vertical)
                    .lineLimit(1...5)
                    .focused($draftFocused)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .glassEffect(in: .rect(cornerRadius: 22))

                sendButton
            }
        }
        .padding(.horizontal)
        .padding(.bottom, 8)
    }

    @ViewBuilder private var sendButton: some View {
        if isJustYou {
            // Just you: nothing opens, it's a note.
            Button("Save note", systemImage: "note.text.badge.plus") { save(draft, photo: photoToSend) }
                .sendStyle(enabled: canSend)
        } else if MFMessageComposeViewController.canSendText() {
            Button("Send", systemImage: "arrow.up") {
                outgoing = Outgoing(text: draft, body: DishChat.messageBody(dish: dish.title, text: draft),
                                    photo: photoToSend)
            }
            .sendStyle(enabled: canSend)
        } else {
            // No Messages here (e.g. the simulator): share another way, or keep it as a note.
            Menu("Send", systemImage: "arrow.up") {
                ShareLink(item: DishChat.messageBody(dish: dish.title, text: draft)) {
                    Label("Share…", systemImage: "square.and.arrow.up")
                }
                Button("Save as note", systemImage: "note.text") { save(draft, photo: photoToSend) }
            }
            .sendStyle(enabled: canSend)
        }
    }

    /// The dish photo as JPEG when you chose to send it.
    private var photoToSend: Data? {
        guard attachPhoto, let data = dish.photo else { return nil }
        return UIImage(data: data)?.jpegData(compressionQuality: 0.8) ?? data
    }

    private func save(_ text: String, photo: Data?) {
        withAnimation {
            if DishChat.saveMine(text, photo: photo, to: dish, in: context) != nil {
                draft = ""
                attachPhoto = false
            }
        }
    }

    /// A message waiting for Apple's Messages.
    struct Outgoing: Identifiable {
        let id = UUID()
        let text: String
        let body: String
        let photo: Data?
    }
}

private extension View {
    /// Round send button in the Friends colour.
    func sendStyle(enabled: Bool) -> some View {
        labelStyle(.iconOnly)
            .font(.title3.weight(.semibold))
            .foregroundStyle(Mode.friends.onAccent)
            .frame(width: 44, height: 44)
            .background(Mode.friends.color.opacity(enabled ? 1 : 0.35), in: .circle)
            .disabled(!enabled)
    }
}

// MARK: - Cooked with

/// Tick the friends you cooked or ate this dish with, or type a new name.
struct CookedWithView: View {
    let dish: DishChat.Row.Dish

    @Environment(\.dismiss) private var dismiss
    @Query private var meals: [Meal]
    @Query private var plans: [ProjectPlan]
    @Query private var ratings: [FriendRating]
    @State private var newName = ""

    private var names: [String] {
        DishChat.clean(DishChat.knownFriends(meals: meals, plans: plans, ratings: ratings) + dish.cookedWith)
    }

    var body: some View {
        NavigationStack {
            List {
                Group {
                    Section {
                        HStack {
                            TextField("New name", text: $newName,
                                      prompt: Text("New name").foregroundStyle(Color.inkSecondary))
                                .textContentType(.name)
                                .onSubmit(addNew)
                            Button("Add", action: addNew)
                                .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    }
                    if !names.isEmpty {
                        Section("Friends") {
                            ForEach(names, id: \.self) { name in
                                let ticked = dish.cookedWith.contains { $0.caseInsensitiveCompare(name) == .orderedSame }
                                Button {
                                    dish.cookedWith = DishChat.toggled(name, in: dish.cookedWith)
                                } label: {
                                    HStack {
                                        Text(name).foregroundStyle(Color.primary)
                                        Spacer()
                                        if ticked { Image(systemName: "checkmark").foregroundStyle(Mode.friends.color) }
                                    }
                                }
                                .accessibilityAddTraits(ticked ? .isSelected : [])
                            }
                        }
                    }
                }
                .listRowBackground(Color.paintCard)
            }
            .paintedList(.friends)
            .navigationTitle("Cooked with")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .tint(Mode.friends.color)
    }

    private func addNew() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        dish.cookedWith = DishChat.clean(dish.cookedWith + [name])
        newName = ""
    }
}

// MARK: - Their reply

/// Add what a friend answered in Messages: pick them, paste or type, and (for cooked dishes) their stars.
struct AddReplyView: View {
    let dish: DishChat.Row.Dish

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var meals: [Meal]
    @Query private var plans: [ProjectPlan]
    @Query private var ratings: [FriendRating]
    @State private var friend = ""
    @State private var text = ""
    @State private var stars = 0

    private var choices: [String] {
        DishChat.clean(dish.cookedWith + DishChat.knownFriends(meals: meals, plans: plans, ratings: ratings))
    }
    private var canSave: Bool {
        !friend.trimmingCharacters(in: .whitespaces).isEmpty
            && (!text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || stars > 0)
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section("From") {
                        TextField("Name", text: $friend, prompt: Text("Name").foregroundStyle(Color.inkSecondary))
                            .textContentType(.name)
                        if !choices.isEmpty {
                            ScrollView(.horizontal) {
                                HStack {
                                    ForEach(choices, id: \.self) { name in
                                        Button(name) { friend = name }
                                            .buttonStyle(.bordered)
                                    }
                                }
                            }
                            .scrollIndicators(.hidden)
                        }
                    }
                    Section("What they said") {
                        TextField("Their reply", text: $text,
                                  prompt: Text("Their reply").foregroundStyle(Color.inkSecondary), axis: .vertical)
                            .lineLimit(2...6)
                        PasteButton(payloadType: String.self) { strings in
                            Task { @MainActor in text = strings.first ?? text }
                        }
                    }
                    if case .meal = dish {
                        Section {
                            StarPicker(stars: $stars)
                        } header: {
                            Text("Their stars (optional)")
                        } footer: {
                            Text("With stars it's saved as their rating.")
                        }
                    }
                }
                .listRowBackground(Color.paintCard)
            }
            .paintedList(.friends)
            .navigationTitle("Add their reply")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        DishChat.addReply(from: friend, text: text, stars: stars, to: dish, in: context)
                        dismiss()
                    }
                    .disabled(!canSave)
                }
            }
            .onAppear { if friend.isEmpty, dish.cookedWith.count == 1 { friend = dish.cookedWith[0] } }
        }
        .tint(Mode.friends.color)
    }
}

// MARK: - Hand over the phone

/// Full screen with only name, stars, one line and Done, so a friend can rate on your phone.
struct HandOverRatingView: View {
    let meal: Meal

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var name = ""
    @State private var stars = 0
    @State private var line = ""

    private var canSave: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && stars > 0 }

    var body: some View {
        VStack(spacing: 28) {
            HStack {
                Button("Cancel", role: .cancel) { dismiss() }
                    .buttonStyle(.glass)
                Spacer()
            }
            Spacer()
            VStack(spacing: 8) {
                Text("How was it?")
                    .font(.largeTitle.bold())
                    .fontDesign(.rounded)
                Text(meal.title)
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)

            TextField("Your name", text: $name, prompt: Text("Your name").foregroundStyle(Color.inkSecondary))
                .textContentType(.name)
                .font(.title3)
                .multilineTextAlignment(.center)
                .padding()
                .glassEffect(in: .rect(cornerRadius: 20))

            StarPicker(stars: $stars)
                .scaleEffect(1.4)
                .padding(.vertical, 8)

            TextField("One line about it", text: $line,
                      prompt: Text("One line about it").foregroundStyle(Color.inkSecondary))
                .multilineTextAlignment(.center)
                .padding()
                .glassEffect(in: .rect(cornerRadius: 20))

            Spacer()
            Button("Done") {
                DishChat.addReply(from: name, text: line, stars: stars, to: .meal(meal), in: context)
                dismiss()
            }
            .buttonStyle(.glassProminent)
            .foregroundStyle(Mode.friends.onAccent)
            .controlSize(.large)
            .disabled(!canSave)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { PaintedWall(mode: .friends) }
        .tint(Mode.friends.color)
    }
}

// MARK: - Apple's Messages

/// Apple's message sheet. You pick the people there. Reports whether it was really sent.
struct MessageComposer: UIViewControllerRepresentable {
    let body: String
    let photo: Data?
    let onFinish: (Bool) -> Void

    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let composer = MFMessageComposeViewController()
        composer.messageComposeDelegate = context.coordinator
        composer.body = body
        if let photo, MFMessageComposeViewController.canSendAttachments() {
            _ = composer.addAttachmentData(photo, typeIdentifier: UTType.jpeg.identifier, filename: "dish.jpg")
        }
        return composer
    }

    func updateUIViewController(_ composer: MFMessageComposeViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, MFMessageComposeViewControllerDelegate {
        let onFinish: (Bool) -> Void
        init(onFinish: @escaping (Bool) -> Void) { self.onFinish = onFinish }

        func messageComposeViewController(_ controller: MFMessageComposeViewController,
                                          didFinishWith result: MessageComposeResult) {
            onFinish(result == .sent)
        }
    }
}

#Preview("Dish chat") {
    let container = try! ModelContainer(for: Meal.self, ProjectMessage.self, ProjectPlan.self, FriendRating.self,
                                        configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    SampleData.insert(into: container.mainContext)
    let meal = try! container.mainContext.fetch(FetchDescriptor<Meal>()).first { !$0.messages.isEmpty }!
    return NavigationStack { DishChatView(dish: .meal(meal)) }
        .modelContainer(container)
}
