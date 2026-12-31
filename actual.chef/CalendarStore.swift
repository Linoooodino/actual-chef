//
//  CalendarStore.swift
//  MyApp
//
//  Reads the user's Calendar events (with full access) so the Journal history
//  can show them next to meals and plans.
//

import SwiftUI
import EventKit
import UIKit

/// A plain copy of an EKEvent, so views don't hold on to EventKit objects.
struct CalendarEvent: Identifiable, Hashable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let isAllDay: Bool
    let color: Color
}

@Observable
final class CalendarStore {
    enum Access { case notAsked, granted, denied }

    private(set) var access: Access = CalendarStore.currentAccess()
    /// Events keyed by the start of each day they touch.
    private(set) var eventsByDay: [Date: [CalendarEvent]] = [:]

    private let store = EKEventStore()
    private var loadedMonth: Date?

    private static func currentAccess() -> Access {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: .granted
        case .notDetermined: .notAsked
        default: .denied          // denied, restricted or write-only
        }
    }

    /// Shows the system pop-up the first time; afterwards it just returns the saved answer.
    func requestAccess() async {
        if access == .notAsked {
            let granted = (try? await store.requestFullAccessToEvents()) ?? false
            access = granted ? .granted : .denied
        } else {
            access = Self.currentAccess()
        }
    }

    /// Loads all events of the month that contains `month`.
    func load(month: Date) {
        access = Self.currentAccess()
        guard access == .granted,
              let interval = Calendar.current.dateInterval(of: .month, for: month) else {
            eventsByDay = [:]
            return
        }
        loadedMonth = month
        let predicate = store.predicateForEvents(withStart: interval.start, end: interval.end, calendars: nil)
        let events = store.events(matching: predicate)
        eventsByDay = Self.group(events.map { Self.copy($0) }, in: interval)
    }

    /// Reloads when anything changes in the Calendar app (also while Chef is open).
    func watchChanges() async {
        for await _ in NotificationCenter.default.notifications(named: .EKEventStoreChanged) {
            if let loadedMonth { load(month: loadedMonth) }
        }
    }

    private static func copy(_ event: EKEvent) -> CalendarEvent {
        CalendarEvent(id: (event.eventIdentifier ?? UUID().uuidString) + "\(event.startDate.timeIntervalSince1970)",
                      title: event.title ?? "Event",
                      start: event.startDate,
                      end: event.endDate,
                      isAllDay: event.isAllDay,
                      color: Color(cgColor: event.calendar?.cgColor ?? UIColor.systemGray.cgColor))
    }

    /// Puts each event on every day it covers inside the month (so a 3-day trip shows on all 3 days).
    static func group(_ events: [CalendarEvent], in month: DateInterval,
                      calendar: Calendar = .current) -> [Date: [CalendarEvent]] {
        var result: [Date: [CalendarEvent]] = [:]
        for event in events {
            var day = calendar.startOfDay(for: max(event.start, month.start))
            // An event ending exactly at midnight doesn't belong to the next day.
            let last = min(event.end.addingTimeInterval(-1), month.end.addingTimeInterval(-1))
            while day <= last {
                result[day, default: []].append(event)
                guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                day = next
            }
            // Zero-length events still show on their start day.
            if event.end <= event.start { result[calendar.startOfDay(for: event.start), default: []].append(event) }
        }
        return result.mapValues { $0.sorted { ($0.isAllDay ? 0 : 1, $0.start) < ($1.isAllDay ? 0 : 1, $1.start) } }
    }
}

/// "In your Calendar" list for the selected day.
struct CalendarEventList: View {
    let events: [CalendarEvent]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("In your Calendar", systemImage: "calendar")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            ForEach(events) { event in
                HStack(spacing: 10) {
                    Capsule().fill(event.color).frame(width: 4, height: 28)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(event.title).font(.subheadline).lineLimit(2)
                        Group {
                            if event.isAllDay {
                                Text("All day")
                            } else {
                                Text(event.start.formatted(date: .omitted, time: .shortened)
                                     + " – " + event.end.formatted(date: .omitted, time: .shortened))
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(in: .rect(cornerRadius: 16))
    }
}
