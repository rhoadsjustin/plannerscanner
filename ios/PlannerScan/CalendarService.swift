import EventKit
import SwiftUI

/// Wraps EventKit: permission, the list of writable calendars, duplicate checks, and saving.
@MainActor
final class CalendarService: ObservableObject {
    private let store = EKEventStore()

    @Published var authorized = false
    @Published var calendars: [EKCalendar] = []

    init() {
        authorized = EKEventStore.authorizationStatus(for: .event) == .fullAccess
        if authorized { reload() }
    }

    func requestAccess() async {
        authorized = (try? await store.requestFullAccessToEvents()) ?? false
        reload()
    }

    func reload() {
        guard authorized else { calendars = []; return }
        calendars = store.calendars(for: .event)
            .filter { $0.allowsContentModifications }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    func calendar(withID id: String) -> EKCalendar? {
        calendars.first { $0.calendarIdentifier == id }
    }

    /// True when the calendar already has an event with the same title on that day.
    /// This is what makes re-scanning the same page safe as the month fills in.
    func exists(title: String, on day: Date, in calendar: EKCalendar) -> Bool {
        let dayStart = Calendar.current.startOfDay(for: day)
        guard let dayEnd = Calendar.current.date(byAdding: .day, value: 1, to: dayStart) else { return false }
        let predicate = store.predicateForEvents(withStart: dayStart, end: dayEnd, calendars: [calendar])
        let wanted = Self.normalize(title)
        return store.events(matching: predicate).contains { Self.normalize($0.title ?? "") == wanted }
    }

    /// Saves every included draft and returns how many were added.
    func save(_ drafts: [DraftEvent], to calendar: EKCalendar) throws -> Int {
        var count = 0
        for draft in drafts where draft.include {
            let event = EKEvent(eventStore: store)
            event.calendar = calendar
            event.title = draft.title
            event.isAllDay = draft.isAllDay
            if draft.isAllDay {
                let day = Calendar.current.startOfDay(for: draft.start)
                event.startDate = day
                event.endDate = day
            } else {
                event.startDate = draft.start
                event.endDate = draft.end
            }
            event.notes = "From the paper planner (PlannerScan). Written as: \(draft.rawText)"
            try store.save(event, span: .thisEvent, commit: false)
            count += 1
        }
        try store.commit()
        return count
    }

    private static func normalize(_ string: String) -> String {
        string.lowercased().filter { $0.isLetter || $0.isNumber }
    }
}
