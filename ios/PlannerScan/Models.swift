import Foundation

/// One planner entry, editable on the review screen before it is saved.
struct DraftEvent: Identifiable, Hashable {
    let id = UUID()
    var include = true
    var title: String
    var start: Date
    var end: Date
    var isAllDay: Bool
    /// The handwriting as the model read it, kept for reference.
    var rawText: String
    var lowConfidence: Bool
    /// An event with the same title already exists on that day in the target calendar.
    var isDuplicate = false
}

/// JSON the model returns for a scanned page.
struct ExtractionResult: Decodable {
    struct Item: Decodable {
        let day: Int
        let title: String
        let start: String?
        let end: String?
        let confidence: String?
        let raw: String?
    }

    let month: Int?
    let year: Int?
    let events: [Item]
}

enum DraftBuilder {
    /// Turns the model's day-number entries into dated drafts for the chosen month.
    static func make(from result: ExtractionResult, month: Int, year: Int) -> [DraftEvent] {
        let calendar = Calendar.current
        guard let firstOfMonth = calendar.date(from: DateComponents(year: year, month: month, day: 1)),
              let dayRange = calendar.range(of: .day, in: .month, for: firstOfMonth) else { return [] }

        var drafts: [DraftEvent] = []
        for item in result.events {
            let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard dayRange.contains(item.day), !title.isEmpty,
                  let day = calendar.date(from: DateComponents(year: year, month: month, day: item.day))
            else { continue }

            let low = (item.confidence ?? "high").lowercased() != "high"
            let raw = item.raw ?? title

            if let startTime = time(item.start, on: day, calendar: calendar) {
                var endTime = time(item.end, on: day, calendar: calendar) ?? startTime.addingTimeInterval(3600)
                if endTime <= startTime { endTime = startTime.addingTimeInterval(3600) }
                drafts.append(DraftEvent(title: title, start: startTime, end: endTime, isAllDay: false,
                                         rawText: raw, lowConfidence: low))
            } else {
                // Default times used only if the user switches off "All day".
                let nine = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
                drafts.append(DraftEvent(title: title, start: nine, end: nine.addingTimeInterval(3600),
                                         isAllDay: true, rawText: raw, lowConfidence: low))
            }
        }
        return drafts.sorted { $0.start < $1.start }
    }

    /// Parses "HH:mm" (24-hour) onto the given day.
    private static func time(_ string: String?, on day: Date, calendar: Calendar) -> Date? {
        guard let string else { return nil }
        let parts = string.split(separator: ":").compactMap { Int($0) }
        guard parts.count >= 2, (0...23).contains(parts[0]), (0...59).contains(parts[1]) else { return nil }
        return calendar.date(bySettingHour: parts[0], minute: parts[1], second: 0, of: day)
    }
}
