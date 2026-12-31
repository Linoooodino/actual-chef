//
//  StoreFeature.swift
//  MyApp
//
//  "My supermarket": pick a store nearby, open its weekly offers (Prospekt),
//  and get a reminder with your list when you arrive there.
//

import SwiftUI
import MapKit
import CoreLocation
import UserNotifications

/// The user's usual supermarket, saved as JSON in UserDefaults.
struct MyStore: Codable, Equatable {
    var name: String
    var latitude: Double
    var longitude: Double
    var website: URL?
    var remindOnArrival = true

    private static let key = "myStore"

    static var saved: MyStore? {
        get {
            UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(MyStore.self, from: $0) }
        }
        set {
            UserDefaults.standard.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: key)
        }
    }

    var coordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }

    /// The same store on the map (by position, so another branch of the same chain doesn't count).
    func isSame(as item: MKMapItem) -> Bool {
        item.location.distance(from: CLLocation(latitude: latitude, longitude: longitude)) < 40
    }
    /// The store's own website from Apple Maps, or the chain's home page; the weekly offers are there.
    var offersURL: URL? { website ?? StoreLinks.homepage(forStoreNamed: name) }
    var directionsURL: URL? { URL(string: "https://maps.apple.com/?daddr=\(latitude),\(longitude)") }
}

/// Schedules (or removes) the "You're at your supermarket" notification.
enum StoreReminder {
    static let id = "store-arrival"

    /// Called whenever the list changes, so the notification always shows the current count.
    static func update(itemCount: Int) {
        let center = UNUserNotificationCenter.current()
        guard let store = MyStore.saved, store.remindOnArrival, itemCount > 0,
              CLLocationManager().authorizationStatus.allowsWhenInUse else {
            center.removePendingNotificationRequests(withIdentifiers: [id])
            return
        }
        let content = UNMutableNotificationContent()
        content.title = "You're at \(store.name)"
        content.body = itemCount == 1 ? "1 thing on your Chef list." : "\(itemCount) things on your Chef list."
        content.sound = .default
        content.userInfo = ["tab": Mode.shop.rawValue]
        let region = CLCircularRegion(center: store.coordinate, radius: 120, identifier: id)
        region.notifyOnEntry = true
        region.notifyOnExit = false
        // A location trigger only needs "While Using the App" location access.
        let trigger = UNLocationNotificationTrigger(region: region, repeats: true)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }
}

extension CLAuthorizationStatus {
    var allowsWhenInUse: Bool { self == .authorizedWhenInUse || self == .authorizedAlways }
}

/// Small card at the top of the shopping list.
struct StoreCard: View {
    /// Re-read when the picker closes.
    var refresh = 0
    let onPick: () -> Void
    @State private var store = MyStore.saved
    @State private var isShowingOffers = false
    @AppStorage(SavedOffers.key) private var offersData = Data()

    private var chain: String? { store.flatMap { StoreChain.chain(forStoreNamed: $0.name) } }
    private var offerCount: Int { SavedOffers.decode(offersData).filter { $0.chain == chain && $0.isValid() }.count }

    var body: some View {
        Group {
            if let store {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label(store.name, systemImage: "storefront").font(.headline)
                        Spacer()
                        Button("Change", action: onPick).font(.subheadline)
                    }
                    HStack {
                        if let url = store.offersURL {
                            Link(destination: url) { Label("Weekly offers", systemImage: "tag") }
                                .accessibilityHint("Opens the store's website with its Prospekt")
                        }
                        if let url = store.directionsURL {
                            Link(destination: url) { Label("Directions", systemImage: "map") }
                        }
                    }
                    .buttonStyle(.glass)
                    .font(.subheadline)
                    if chain != nil {
                        Button { isShowingOffers = true } label: {
                            HStack {
                                Label(offerCount == 0 ? "Add this week's offers" : "\(offerCount) offer\(offerCount == 1 ? "" : "s") this week",
                                      systemImage: "tag.fill")
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .font(.subheadline.weight(.semibold))
                        .accessibilityHint("Scan a leaflet, add offers by hand or see this week's offers")
                    }
                }
            } else {
                Button(action: onPick) {
                    HStack(spacing: 12) {
                        Image(systemName: "storefront").font(.title2).foregroundStyle(.tint)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Pick your supermarket").font(.headline)
                            Text("See its weekly offers and get your list when you arrive.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(in: .rect(cornerRadius: 20))
        .onChange(of: refresh) { store = MyStore.saved }
        .sheet(isPresented: $isShowingOffers) { OffersView(chain: chain) }
    }
}

/// Finds supermarkets near you with Apple Maps. Pick one on the map, or switch to a list.
struct StorePickerView: View {
    enum Layout: String, CaseIterable { case map = "Map", list = "List" }

    @Environment(\.dismiss) private var dismiss
    @AppStorage("storePickerLayout") private var layout = Layout.map
    @State private var query = ""
    @State private var results: [MKMapItem] = []
    @State private var here: CLLocation?
    @State private var isLoading = false
    @State private var message: String?
    @State private var remind = MyStore.saved?.remindOnArrival ?? true
    @State private var selected: MKMapItem?
    @State private var isConfirmingRemove = false
    @State private var position: MapCameraPosition = .userLocation(fallback: .automatic)

    var body: some View {
        NavigationStack {
            Group {
                switch layout {
                case .map: mapView
                case .list: listView
                }
            }
            .safeAreaBar(edge: .bottom) { bottomBar }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "REWE, Lidl, EDEKA…")
            .onSubmit(of: .search) { Task { await search() } }
            .navigationTitle("My supermarket")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    // One button to switch: shows what you'll get.
                    Button(layout == .map ? "List" : "Map",
                           systemImage: layout == .map ? "list.bullet" : "map") {
                        withAnimation { layout = layout == .map ? .list : .map }
                    }
                    .labelStyle(.titleAndIcon)
                }
            }
            // Removing asks first, so a stray tap can't wipe the chosen store.
            .confirmationDialog("Remove \(MyStore.saved?.name ?? "your supermarket")?",
                                isPresented: $isConfirmingRemove, titleVisibility: .visible) {
                Button("Remove", role: .destructive) {
                    MyStore.saved = nil
                    StoreReminder.update(itemCount: 0)
                    dismiss()
                }
            } message: {
                Text("You won't get the arrival reminder any more.")
            }
            .task { await search() }
            .onChange(of: remind) {
                guard var store = MyStore.saved else { return }
                store.remindOnArrival = remind
                MyStore.saved = store
            }
        }
    }

    // MARK: Map

    private var mapView: some View {
        Map(position: $position, selection: $selected) {
            UserAnnotation()
            ForEach(results, id: \.self) { item in
                Marker(item: item)
                    .tint(MyStore.saved?.isSame(as: item) == true ? Mode.shop.color : .orange)
                    .tag(item)
            }
        }
        .mapControls {
            MapUserLocationButton()
            MapCompass()
        }
        .overlay {
            if isLoading { ProgressView().padding().glassEffect() }
        }
    }

    // MARK: List

    private var listView: some View {
        List {
            Group {
                if isLoading {
                    HStack { ProgressView(); Text("Looking for supermarkets nearby…") }
                } else if let message {
                    Text(message).foregroundStyle(.secondary)
                }
                ForEach(results, id: \.self) { item in
                    Button { Task { await choose(item) } } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name ?? "Supermarket").foregroundStyle(.primary)
                                if let distance = distance(to: item) {
                                    Text(distance).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if MyStore.saved?.isSame(as: item) == true {
                                Image(systemName: "checkmark").foregroundStyle(Mode.shop.color)
                            }
                        }
                        .contentShape(.rect)
                    }
                    // Plain style: normal black/grey text instead of green-tinted button text.
                    .buttonStyle(.plain)
                }
            }
            .listRowBackground(Color.paintCard)
        }
        .paintedList(.shop)
    }

    // MARK: Bottom bar

    /// On the map: the tapped store with a "Choose" button. Always: the arrival reminder switch.
    private var bottomBar: some View {
        VStack(spacing: 10) {
            if layout == .map, let selected {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(selected.name ?? "Supermarket").font(.headline)
                        if let distance = distance(to: selected) {
                            Text(distance).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Button("Choose") { Task { await choose(selected) } }
                        .buttonStyle(.glassProminent)
                        .tint(Mode.shop.color)
                        .foregroundStyle(Mode.shop.onAccent)
                }
            } else if layout == .map, !isLoading {
                Text(message ?? "Tap a pin to pick your supermarket.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Toggle("Remind me when I arrive", systemImage: "bell.badge", isOn: $remind)
                .font(.subheadline)
            if MyStore.saved != nil {
                Button("Remove my supermarket", role: .destructive) { isConfirmingRemove = true }
                    .font(.footnote)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding()
        .glassEffect(in: .rect(cornerRadius: 24))
        .padding(.horizontal)
        .padding(.bottom, 4)
        .animation(.snappy, value: selected)
    }

    private func distance(to item: MKMapItem) -> String? {
        guard let here else { return nil }
        let meters = item.location.distance(from: here)
        return Measurement(value: meters, unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .road))
    }

    private func search() async {
        isLoading = true
        message = nil
        defer { isLoading = false }
        if here == nil { here = await StoreLocator.currentLocation() }
        guard let here else {
            message = "Chef needs your location to find stores nearby. You can allow it in Settings."
            return
        }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query.isEmpty ? "Supermarket" : query
        request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.foodMarket])
        request.resultTypes = .pointOfInterest
        request.region = MKCoordinateRegion(center: here.coordinate, latitudinalMeters: 6000, longitudinalMeters: 6000)
        do {
            let response = try await MKLocalSearch(request: request).start()
            // Only real food stores: Maps sometimes adds shops, bistros or stations that match the words.
            results = response.mapItems
                .filter { StoreLinks.looksLikeGroceryStore(name: $0.name ?? "", isFoodMarket: $0.pointOfInterestCategory == .foodMarket) }
                .sorted { $0.location.distance(from: here) < $1.location.distance(from: here) }
            selected = nil
            if results.isEmpty { message = "No supermarkets found nearby." }
            withAnimation { position = .automatic }      // fit all pins on the map
        } catch {
            print("Store search failed:", error)
            results = []
            message = "No supermarkets found. Try searching for the name."
        }
    }

    private func choose(_ item: MKMapItem) async {
        let name = item.name ?? "Supermarket"
        MyStore.saved = MyStore(name: name, latitude: item.location.coordinate.latitude,
                                longitude: item.location.coordinate.longitude,
                                website: item.url, remindOnArrival: remind)
        if remind { _ = await StoreReminder.requestPermission() }
        dismiss()
    }
}

/// Gets the current location once.
enum StoreLocator {
    static func currentLocation() async -> CLLocation? {
        // Asks for "While Using the App" access the first time.
        let session = CLServiceSession(authorization: .whenInUse)
        defer { session.invalidate() }
        do {
            for try await update in CLLocationUpdate.liveUpdates() {
                if let location = update.location { return location }
                if update.authorizationDenied || update.authorizationDeniedGlobally
                    || update.authorizationRestricted { return nil }
            }
        } catch {
            print("Location failed:", error)
        }
        return nil
    }
}
