//
//  TeachChefView.swift
//  Chef
//
//  "Show Chef what it missed": after a scan, the Chef points at the food Chef didn't find.
//  Photos: draw a box around it. Receipts: tap the line. See ScanLessons for what is kept.
//

import SwiftData
import SwiftUI

/// What the Chef can point at: the scanned photo, or the receipt pages (only in memory, never saved).
enum TeachSource {
    case photo(CGImage, place: String)
    case receipt([CGImage])
}

struct TeachChefView: View {
    let source: TeachSource
    /// A food the Chef taught, so the check list gets it right away.
    let onTaught: (_ name: String, _ place: String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                switch source {
                case .photo(let image, let place): TeachPhotoView(image: image, place: place, onTaught: onTaught)
                case .receipt(let pages): TeachReceiptView(pages: pages, onTaught: onTaught)
                }
            }
            .background { PaintedWall(mode: .shop) }
            .navigationTitle("Show Chef what it missed")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done", role: .close) { dismiss() } }
            }
        }
    }
}

// MARK: - Photo: draw a box

private struct TeachPhotoView: View {
    let image: CGImage
    let place: String
    let onTaught: (String, String) -> Void
    @Environment(\.modelContext) private var context
    /// The box being drawn, 0…1 from the top left of the photo.
    @State private var box: CGRect?
    @State private var dragStart: CGPoint?
    @State private var name = ""
    @State private var isSaving = false
    @State private var message: String?
    @FocusState private var naming: Bool

    private var canTeach: Bool {
        guard let box else { return false }
        return box.width > 0.04 && box.height > 0.04 && !name.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Draw a box around the food Chef missed, then name it.")
                    .font(.subheadline)
                    .foregroundStyle(Color.inkSecondary)

                Image(decorative: image, scale: 1)
                    .resizable()
                    .aspectRatio(CGFloat(image.width) / CGFloat(image.height), contentMode: .fit)
                    .overlay { GeometryReader { proxy in drawing(in: proxy.size) } }
                    .clipShape(.rect(cornerRadius: 16))
                    .accessibilityLabel("Your photo. Drag to draw a box around a food.")

                TextField("What is it?", text: $name, prompt: Text("What is it?").foregroundStyle(Color.inkSecondary))
                    .textFieldStyle(.roundedBorder)
                    .focused($naming)
                    .submitLabel(.done)
                if !suggestions.isEmpty {
                    ScrollView(.horizontal) {
                        HStack {
                            ForEach(suggestions, id: \.self) { food in
                                Button(food) { name = food }.buttonStyle(.glass)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }

                Button {
                    Task { await teach() }
                } label: {
                    Label(isSaving ? "Learning…" : "Teach Chef", systemImage: "graduationcap")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .foregroundStyle(Mode.shop.onAccent)
                .controlSize(.large)
                .disabled(!canTeach || isSaving)

                if let message {
                    Label(message, systemImage: "checkmark.circle.fill")
                        .font(.subheadline)
                        .transition(.blurReplace)
                }
                Text("Chef keeps only the part inside your box, on this iPhone, to spot it in later photos.")
                    .font(.caption)
                    .foregroundStyle(Color.inkSecondary)
            }
            .padding()
        }
        .scrollDismissesKeyboard(.interactively)
    }

    /// Catalog foods that start with what's typed.
    private var suggestions: [String] {
        let typed = name.trimmingCharacters(in: .whitespaces).lowercased()
        guard typed.count >= 2 else { return [] }
        return GroceryCatalog.allItems.map(\.name).filter { $0.lowercased().hasPrefix(typed) && $0.lowercased() != typed }
            .prefix(6).map { $0 }
    }

    /// The drag area and the box on top of the photo.
    private func drawing(in size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear.contentShape(.rect)
            if let box {
                Rectangle()
                    .strokeBorder(Color.white, style: StrokeStyle(lineWidth: 3, dash: [8, 5]))
                    .background(Color.white.opacity(0.15))
                    .frame(width: box.width * size.width, height: box.height * size.height)
                    .offset(x: box.minX * size.width, y: box.minY * size.height)
                    .shadow(radius: 3)
            }
        }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let start = dragStart ?? value.startLocation
                    dragStart = start
                    let end = value.location
                    let rect = CGRect(x: min(start.x, end.x), y: min(start.y, end.y),
                                      width: abs(end.x - start.x), height: abs(end.y - start.y))
                        .intersection(CGRect(origin: .zero, size: size))
                    box = CGRect(x: rect.minX / size.width, y: rect.minY / size.height,
                                 width: rect.width / size.width, height: rect.height / size.height)
                }
                .onEnded { _ in
                    dragStart = nil
                    if name.isEmpty { naming = true }
                }
        )
    }

    private func teach() async {
        guard let box, let cutout = ScanLessons.crop(image, to: box) else { return }
        let food = ScanReview.clean(name)
        isSaving = true
        defer { isSaving = false }
        let print = try? await ScanLessons.featurePrint(of: cutout)
        context.insert(ScanLesson(kind: ScanLessons.photo, name: food, place: place,
                                  cutout: ScanLessons.smallJPEG(cutout), featurePrint: print))
        onTaught(food, place)
        withAnimation {
            message = "Learned \(food). Draw another box, or tap Done."
            self.box = nil
            name = ""
        }
    }
}

// MARK: - Receipt: tap the line

private struct TeachReceiptView: View {
    let pages: [CGImage]
    let onTaught: (String, String) -> Void
    @Environment(\.modelContext) private var context
    /// Text boxes per page; only in memory while this screen is open.
    @State private var boxes: [[TextReader.Box]] = []
    @State private var picked: TextReader.Box?
    @State private var name = ""
    @State private var message: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Tap the line Chef missed, then say which food it is.")
                    .font(.subheadline)
                    .foregroundStyle(Color.inkSecondary)
                if let picked {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(picked.text).font(.headline.monospaced())
                        TextField("Which food is this?", text: $name,
                                  prompt: Text("Which food is this?").foregroundStyle(Color.inkSecondary))
                            .textFieldStyle(.roundedBorder)
                        Button("Teach Chef", systemImage: "graduationcap") { teach(picked) }
                            .buttonStyle(.glassProminent)
                            .foregroundStyle(Mode.shop.onAccent)
                            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    .padding()
                    .glassEffect(in: .rect(cornerRadius: 20))
                }
                if let message {
                    Label(message, systemImage: "checkmark.circle.fill").font(.subheadline)
                }
                ForEach(pages.indices, id: \.self) { index in
                    Image(decorative: pages[index], scale: 1)
                        .resizable()
                        .aspectRatio(CGFloat(pages[index].width) / CGFloat(pages[index].height), contentMode: .fit)
                        .overlay {
                            GeometryReader { proxy in
                                ForEach(index < boxes.count ? boxes[index] : []) { box in
                                    let isPicked = picked?.id == box.id
                                    Rectangle()
                                        .fill(Color.yellow.opacity(isPicked ? 0.45 : 0.12))
                                        .frame(width: box.rect.width * proxy.size.width,
                                               height: box.rect.height * proxy.size.height)
                                        .offset(x: box.rect.minX * proxy.size.width, y: box.rect.minY * proxy.size.height)
                                        .onTapGesture { withAnimation { picked = box; name = "" } }
                                        .accessibilityLabel(box.text)
                                        .accessibilityAddTraits(.isButton)
                                }
                            }
                        }
                        .clipShape(.rect(cornerRadius: 12))
                }
                Text("Chef keeps only a scrambled code of the line, never the receipt or its text.")
                    .font(.caption)
                    .foregroundStyle(Color.inkSecondary)
            }
            .padding()
        }
        .task {
            var found: [[TextReader.Box]] = []
            for page in pages { found.append((try? await TextReader.boxes(in: page)) ?? []) }
            boxes = found
        }
    }

    private func teach(_ line: TextReader.Box) {
        guard let code = ScanLessons.code(forLine: line.text) else {
            message = "That line is too short to remember. Try the product name."
            return
        }
        let food = ScanReview.clean(name)
        let place = ReceiptReader.place(for: food)
        context.insert(ScanLesson(kind: ScanLessons.receipt, name: food, place: place, lineCode: code))
        onTaught(food, place)
        withAnimation {
            message = "Learned \(food). Tap another line, or tap Done."
            picked = nil
            name = ""
        }
    }
}

// MARK: - Settings → What Chef has learned

struct LearnedView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \ScanLesson.date, order: .reverse) private var lessons: [ScanLesson]
    @State private var confirmsForget = false

    var body: some View {
        Form {
            Group {
                Section {
                    if lessons.isEmpty {
                        Text("Nothing yet. After a scan, tap \"Show Chef what it missed\".")
                            .foregroundStyle(Color.inkSecondary)
                    }
                    ForEach(lessons) { lesson in
                        HStack(spacing: 12) {
                            if let data = lesson.cutout, let picture = UIImage(data: data) {
                                Image(uiImage: picture).resizable().scaledToFill()
                                    .frame(width: 48, height: 48)
                                    .clipShape(.rect(cornerRadius: 10))
                                    .accessibilityHidden(true)
                            } else {
                                Image(systemName: lesson.kind == ScanLessons.receipt ? "doc.text" : "photo")
                                    .font(.title2)
                                    .frame(width: 48, height: 48)
                                    .accessibilityHidden(true)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(lesson.name).font(.headline)
                                Text(lesson.kind == ScanLessons.receipt ? "Receipt line"
                                     : "Photo, \(PantryLogic.displayName(for: lesson.place))")
                                    .font(.subheadline)
                                    .foregroundStyle(Color.inkSecondary)
                            }
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets { context.delete(lessons[index]) }
                    }
                } footer: {
                    Text("Everything stays on this iPhone. Swipe to forget one.")
                }
                if !lessons.isEmpty {
                    Section {
                        Button("Forget everything", systemImage: "trash", role: .destructive) { confirmsForget = true }
                    }
                }
            }
            .listRowBackground(Color.paintCard)
        }
        .paintedList(.cook)
        .navigationTitle("What Chef has learned")
        .confirmationDialog("Forget everything Chef learned from your scans?", isPresented: $confirmsForget,
                            titleVisibility: .visible) {
            Button("Forget everything", role: .destructive) {
                for lesson in lessons { context.delete(lesson) }
            }
        }
    }
}
