//
//  AmountCard.swift
//  MyApp
//
//  "How much?" — the tapped tile grows into the middle of the screen with the usual amounts below it.
//  Used on the shopping list and in "At home".
//

import SwiftUI

extension EnvironmentValues {
    /// Set by `amountPrompt`, so tiles know where the card should grow out of.
    @Entry var amountZoom: Namespace.ID? = nil
}

/// Marks a tile as the place the "How much?" card grows from.
struct AmountZoomSource: ViewModifier {
    let id: String
    @Environment(\.amountZoom) private var zoom

    func body(content: Content) -> some View {
        if let zoom {
            content.matchedTransitionSource(id: id, in: zoom)
        } else {
            content
        }
    }
}

private struct AmountRequest: Identifiable {
    let name: String
    var id: String { name }
}

/// Shows the "How much?" card while `food` is set, then calls `onPick` with the food and the amount ("" for none).
struct AmountPrompt: ViewModifier {
    @Binding var food: String?
    var mode: Mode = .shop
    let onPick: (_ name: String, _ amount: String) -> Void
    @Namespace private var zoom

    func body(content: Content) -> some View {
        content
            .environment(\.amountZoom, zoom)
            .fullScreenCover(item: Binding(get: { food.map(AmountRequest.init) }, set: { food = $0?.name })) { request in
                AmountCard(name: request.name, mode: mode) { amount in
                    food = nil
                    if let amount { onPick(request.name, amount) }
                }
                .presentationBackground(.clear)
                .navigationTransition(.zoom(sourceID: request.name, in: zoom))
            }
    }
}

extension View {
    func amountPrompt(for food: Binding<String?>, mode: Mode = .shop,
                      onPick: @escaping (_ name: String, _ amount: String) -> Void) -> some View {
        modifier(AmountPrompt(food: food, mode: mode, onPick: onPick))
    }
}

/// The tile, big and in the middle, with the amounts people usually buy, your own amount, or none.
struct AmountCard: View {
    @AppStorage("units") private var units = UnitSystem.localDefault.rawValue
    let name: String
    var mode: Mode = .shop
    /// True when changing a food that's already on the list.
    var editing = false
    /// Its amount now, shown while editing.
    var current = ""
    /// Shown while editing: takes the food off the list.
    var onRemove: (() -> Void)? = nil
    /// The amount picked ("" for "Just add it"), or nil when cancelled.
    let onDone: (String?) -> Void
    @State private var typed = ""

    var body: some View {
        ZStack {
            Color.black.opacity(0.35)
                .ignoresSafeArea()
                .onTapGesture { onDone(nil) }
                .accessibilityLabel("Cancel")
                .accessibilityAddTraits(.isButton)

            VStack(spacing: 18) {
                VStack(spacing: 6) {
                    FoodIcon(name: name, size: 96)
                    Text(name)
                        .font(.title2.bold())
                        .multilineTextAlignment(.center)
                    if editing, !current.isEmpty {
                        Text("On your list: \(AmountText.display(current, in: UnitSystem(rawValue: units) ?? .metric))")
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .foregroundStyle(mode.onAccent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 22)
                .background(mode.color, in: .rect(cornerRadius: 24))

                Text("How much?")
                    .font(.headline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)

                FlowLayout(spacing: 8) {
                    ForEach(CommonAmounts.options(for: name), id: \.self) { amount in
                        // Shown in your units, saved as the usual metric amount.
                        let shown = AmountText.display(amount, in: UnitSystem(rawValue: units) ?? .metric)
                        Button(shown) { onDone(amount) }
                            .buttonStyle(.glass)
                            .accessibilityLabel("\(shown) \(name)")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack {
                    TextField("Other, e.g. 3 or 750 g", text: $typed)
                        .textFieldStyle(.roundedBorder)
                        .submitLabel(.done)
                        .onSubmit(addTyped)
                    Button(editing ? "Save" : "Add", action: addTyped)
                        .buttonStyle(.glassProminent)
                        .tint(mode.color)
                        .foregroundStyle(mode.onAccent)
                        .disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty)
                }

                HStack {
                    Button("Cancel", role: .cancel) { onDone(nil) }
                    Spacer()
                    Button(editing ? "No amount" : "Just add it") { onDone("") }
                        .fontWeight(.semibold)
                }
                if let onRemove {
                    Button("Remove from list", systemImage: "trash", role: .destructive, action: onRemove)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(20)
            .frame(maxWidth: 380)
            .glassEffect(in: .rect(cornerRadius: 32))
            .padding()
        }
    }

    /// "3" becomes "3×", "750g" becomes "750 g", like when you type "3 apples".
    private func addTyped() {
        let text = typed.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        let parsed = GroceryInput.parse("\(text) \(name)").amount
        onDone(parsed.isEmpty ? text : parsed)
    }
}

#Preview("How much?") {
    AmountCard(name: "Milk") { _ in }
        .background { PaintedWall(mode: .shop) }
}
