//
//  OffersView.swift
//  MyApp
//
//  Managing your chain's weekly offers: scan a leaflet screenshot, type an offer, or load demo offers.
//  Everything stays on this iPhone. No prices and no images are saved.
//

import PhotosUI
import SwiftUI

struct OffersView: View {
    let chain: String?
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SavedOffers.key) private var offersData = Data()
    @State private var pickedScreenshot: PhotosPickerItem?
    @State private var isReading = false
    @State private var message: String?
    @State private var review: [OfferCandidate]?
    @State private var reviewUsedAI = true

    private var offers: [StoreOffer] {
        SavedOffers.decode(offersData).filter { $0.chain == chain }.sorted { $0.product < $1.product }
    }

    var body: some View {
        NavigationStack {
            List {
                Group {
                    if let chain {
                        Section {
                            Link(destination: URL(string: "https://www.kaufda.de")!) {
                                Label("Open \(chain)'s Prospekt on kaufDA", systemImage: "safari")
                            }
                            PhotosPicker(selection: $pickedScreenshot, matching: .screenshots) {
                                HStack {
                                    Label("Scan a leaflet screenshot", systemImage: "text.viewfinder")
                                    if isReading { Spacer(); ProgressView() }
                                }
                            }
                            .disabled(isReading)
                            Button("Add an offer by hand", systemImage: "plus") {
                                reviewUsedAI = true
                                review = [OfferCandidate(product: "", item: nil, include: true)]
                            }
                        } header: {
                            Text("Add offers")
                        } footer: {
                            Text(message ?? "Open the leaflet on kaufDA, take a screenshot, then scan it here. Chef reads it on your iPhone and keeps only the product names, never the picture or prices.")
                        }

                        Section("This week at \(chain)") {
                            if offers.isEmpty {
                                Text("No offers yet.").foregroundStyle(.secondary)
                            }
                            ForEach(offers) { offer in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(offer.product).font(.subheadline.weight(.semibold))
                                    Text(subtitle(offer)).font(.caption).foregroundStyle(.secondary)
                                }
                                .opacity(offer.isValid() ? 1 : 0.5)
                            }
                            .onDelete { indexes in
                                let ids = Set(indexes.map { offers[$0].id })
                                SavedOffers().save(SavedOffers().load().filter { !ids.contains($0.id) })
                            }
                        }

                        Section {
                            Button("Add demo offers", systemImage: "wand.and.stars") {
                                Task { SavedOffers().add(try await DemoOfferSource().offers(for: chain)) }
                            }
                            if !offers.isEmpty {
                                Button("Remove all \(chain) offers", systemImage: "trash", role: .destructive) {
                                    SavedOffers().save(SavedOffers().load().filter { $0.chain != chain })
                                }
                            }
                        }
                    } else {
                        Section {
                            Text("Pick a supermarket from a known chain (REWE, EDEKA, Lidl, Aldi, Kaufland, Penny, Netto, Norma, Globus or tegut) to collect its offers.")
                        }
                    }
                }
                .listRowBackground(Color.paintCard)
            }
            .paintedList(.shop)
            .navigationTitle("Offers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .task(id: pickedScreenshot) { await read() }
            .sheet(isPresented: Binding(get: { review != nil }, set: { if !$0 { review = nil } })) {
                if let chain {
                    LeafletReviewView(chain: chain, rows: review ?? [], usedAI: reviewUsedAI) { saved in
                        message = saved == 0 ? "Nothing saved." : "Saved \(saved) offer\(saved == 1 ? "" : "s")."
                    }
                }
            }
            .onAppear { SavedOffers().removeExpired() }
        }
    }

    private func subtitle(_ offer: StoreOffer) -> String {
        let until = offer.validUntil.formatted(.dateTime.weekday(.abbreviated).day().month())
        let match = offer.item.map { "Matches \($0)" } ?? "No list item"
        return "\(match) · until \(until)"
    }

    /// Reads the screenshot in memory only; the picture is dropped as soon as the text is read.
    private func read() async {
        guard let pickedScreenshot else { return }
        isReading = true
        message = nil
        defer { isReading = false; self.pickedScreenshot = nil }
        guard let data = try? await pickedScreenshot.loadTransferable(type: Data.self),
              let image = PhotoTools.cgImage(from: data) else {
            message = "Couldn't open that screenshot."
            return
        }
        do {
            let result = try await LeafletReader.candidates(from: image)
            if result.rows.isEmpty {
                message = "Chef couldn't find any products in that screenshot."
            } else {
                reviewUsedAI = result.usedAI
                review = result.rows
            }
        } catch {
            message = "Chef couldn't read that screenshot. Try a sharper one, or add offers by hand."
        }
    }
}

/// Check every product before it's saved: fix the name, pick the list item it matches, set the dates.
struct LeafletReviewView: View {
    let chain: String
    @State var rows: [OfferCandidate]
    var usedAI = true
    let onSave: (Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var validFrom = Date.now
    @State private var validUntil = OfferDates.comingSaturday()

    private let listNames = GroceryCatalog.allItems.map(\.name).sorted()
    private var count: Int { rows.filter { $0.include && !$0.product.trimmingCharacters(in: .whitespaces).isEmpty }.count }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        DatePicker("Valid from", selection: $validFrom, displayedComponents: .date)
                        DatePicker("Valid until", selection: $validUntil, in: validFrom..., displayedComponents: .date)
                    } footer: {
                        if !usedAI {
                            Text("Apple Intelligence isn't available, so here are the lines Chef read. Switch on the products you want and pick which list item each one is.")
                        }
                    }
                    Section {
                        ForEach($rows) { $row in
                            VStack(alignment: .leading, spacing: 6) {
                                Toggle(isOn: $row.include) {
                                    TextField("Product, as in the leaflet", text: $row.product, prompt: Text("Product, as in the leaflet").foregroundStyle(Color.inkSecondary))
                                        .font(.subheadline.weight(.semibold))
                                }
                                if row.include {
                                    Picker("Matches", selection: $row.item) {
                                        Text("No list item").tag(String?.none)
                                        ForEach(listNames, id: \.self) { Text($0).tag(Optional($0)) }
                                    }
                                    .font(.subheadline)
                                }
                            }
                            .opacity(row.include ? 1 : 0.6)
                        }
                        .onDelete { rows.remove(atOffsets: $0) }
                        Button("Add a product", systemImage: "plus") {
                            rows.append(OfferCandidate(product: "", item: nil, include: true))
                        }
                    } header: {
                        Text("Products at \(chain)")
                    } footer: {
                        Text("Only the list item you pick gets the tag. “Haferdrink” is Oat milk, not Milk.")
                    }
                }
                .listRowBackground(Color.paintCard)
            }
            .paintedList(.shop)
            .navigationTitle("Check the offers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save \(count)", action: save).disabled(count == 0)
                }
            }
        }
    }

    private func save() {
        let offers = rows.compactMap { row -> StoreOffer? in
            let product = row.product.trimmingCharacters(in: .whitespaces)
            guard row.include, !product.isEmpty else { return nil }
            return StoreOffer(chain: chain, product: product, item: row.item, validFrom: validFrom,
                              validUntil: validUntil, source: usedAI ? .leaflet : .manual)
        }
        SavedOffers().add(offers)
        onSave(offers.count)
        dismiss()
    }
}

#Preview("Offers") {
    OffersView(chain: "REWE")
}

#Preview("Check the offers") {
    LeafletReviewView(chain: "REWE", rows: [
        OfferCandidate(product: "Weihenstephan H-Milch 3,5 %", item: "Milk", include: true),
        OfferCandidate(product: "Oatly Haferdrink Barista", item: "Oat milk", include: true),
        OfferCandidate(product: "Ariel Waschmittel Pods", item: nil, include: false),
    ]) { _ in }
}
