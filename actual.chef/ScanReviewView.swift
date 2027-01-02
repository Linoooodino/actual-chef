//
//  ScanReviewView.swift
//  MyApp
//
//  After every scan: check what Chef found, fix it, then add. Nothing is saved before "Add".
//

import SwiftData
import SwiftUI

struct ScanReviewView: View {
    @State var rows: [ScanCandidate]
    let onAdd: ([ScanCandidate]) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    private var count: Int { rows.filter(\.include).count }

    var body: some View {
        NavigationStack {
            List {
                Group {
                    Section {
                        ForEach($rows) { $row in
                            ScanReviewRow(row: $row)
                                .swipeActions(edge: .leading) {
                                    // Chef saw something that isn't there: note it in the suggestions box.
                                    Button("Chef got this wrong", systemImage: "exclamationmark.bubble") {
                                        let name = row.name
                                        Suggestions.add(kind: Suggestions.scan,
                                                        text: "Chef found this, but it wasn't there", food: name, in: context)
                                        withAnimation { rows.removeAll { $0.id == row.id } }
                                    }
                                    .tint(.orange)
                                }
                        }
                        .onDelete { rows.remove(atOffsets: $0) }
                    } footer: {
                        Text("Switch off or swipe away anything that's wrong. Swipe right to tell Chef it got something wrong. ~ dates are a cautious guess, not a safety check.")
                    }
                    Section {
                        Button("Add something Chef missed", systemImage: "plus") {
                            rows.append(ScanCandidate(name: "", place: rows.last?.place ?? "Fridge", bestBy: nil,
                                                      bestByIsGuess: false, include: true, alreadyHave: false))
                        }
                    }
                }
                .listRowBackground(Color.paintCard)
            }
            .paintedList(.shop)
            .navigationTitle("Check what Chef found")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add \(count)") {
                        onAdd(rows)
                        dismiss()
                    }
                    .disabled(count == 0)
                }
            }
        }
    }
}

private struct ScanReviewRow: View {
    @Binding var row: ScanCandidate

    private var hasDate: Binding<Bool> {
        Binding(get: { row.bestBy != nil }, set: { on in
            if on {
                let guess = PantryLogic.estimatedUseBy(for: row.name, place: row.place)
                row.bestBy = guess ?? Calendar.current.date(byAdding: .day, value: 3, to: .now)
                row.bestByIsGuess = guess != nil
            } else {
                row.bestBy = nil
                row.bestByIsGuess = false
            }
        })
    }

    private var date: Binding<Date> {
        Binding(get: { row.bestBy ?? .now }, set: { row.bestBy = $0; row.bestByIsGuess = false })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Toggle(isOn: $row.include) {
                    TextField("Food", text: $row.name, prompt: Text("Food").foregroundStyle(Color.inkSecondary)).font(.body.weight(.semibold))
                }
            }
            if row.alreadyHave {
                Label("You already have this", systemImage: "checkmark.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if row.include {
                Picker("Place", selection: $row.place) {
                    ForEach(PantryLogic.places, id: \.self) { Text(PantryLogic.displayName(for: $0)) }
                }
                .pickerStyle(.segmented)
                HStack {
                    Toggle(row.bestByIsGuess ? "Use by (~ guess)" : "Use by", isOn: hasDate)
                        .font(.subheadline)
                    if row.bestBy != nil {
                        DatePicker("Use by", selection: date, displayedComponents: .date).labelsHidden()
                    }
                }
            }
        }
        .padding(.vertical, 4)
        .opacity(row.include ? 1 : 0.6)
    }
}

#Preview {
    ScanReviewView(rows: ScanReview.candidates(
        from: [("milk", "Fridge"), ("Eggs", "fridge"), ("Weird sauce", "Shelf"), ("milk", "Fridge")],
        existing: [PantryItem(name: "Eggs")])) { _ in }
}
