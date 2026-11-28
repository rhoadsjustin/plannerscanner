import SwiftUI

/// Everything the scan found, editable, before anything touches the shared calendar.
struct ReviewView: View {
    @EnvironmentObject private var calendarService: CalendarService
    @Environment(\.dismiss) private var dismiss

    @State var drafts: [DraftEvent]
    let calendarID: String
    let warning: String?

    @State private var savedCount: Int?
    @State private var errorMessage: String?

    private var includedCount: Int { drafts.filter(\.include).count }

    var body: some View {
        List {
            if let warning {
                Section {
                    Label(warning, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }

            Section {
                ForEach($drafts) { $draft in
                    DraftRow(draft: $draft)
                }
            } footer: {
                Text("Orange entries were hard to read. Check them against the page.")
            }
        }
        .navigationTitle("Review")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button(action: save) {
                Text(includedCount == 1 ? "Add 1 event" : "Add \(includedCount) events")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(includedCount == 0)
            .padding()
            .background(.bar)
        }
        .alert("Added to calendar", isPresented: Binding(
            get: { savedCount != nil },
            set: { if !$0 { savedCount = nil } }
        )) {
            Button("Done") { dismiss() }
        } message: {
            Text(savedCount == 1 ? "1 event added." : "\(savedCount ?? 0) events added.")
        }
        .alert("Couldn't save", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func save() {
        guard let calendar = calendarService.calendar(withID: calendarID) else {
            errorMessage = "The chosen calendar is no longer available."
            return
        }
        // Keep the end on the same day as the start, and after it.
        let cleaned = drafts.map { draft -> DraftEvent in
            var draft = draft
            let parts = Calendar.current.dateComponents([.hour, .minute], from: draft.end)
            let sameDayEnd = Calendar.current.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0,
                                                   second: 0, of: draft.start) ?? draft.end
            draft.end = sameDayEnd > draft.start ? sameDayEnd : draft.start.addingTimeInterval(3600)
            return draft
        }
        do {
            savedCount = try calendarService.save(cleaned, to: calendar)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct DraftRow: View {
    @Binding var draft: DraftEvent
    @State private var expanded = false

    private var summary: String {
        let day = draft.start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        if draft.isAllDay { return "\(day) · All day" }
        return "\(day) · \(draft.start.formatted(date: .omitted, time: .shortened))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Toggle("Include", isOn: $draft.include).labelsHidden()
                VStack(alignment: .leading, spacing: 2) {
                    TextField("Title", text: $draft.title)
                        .font(.body.weight(.medium))
                    Text(summary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    if draft.isDuplicate {
                        Label("Already on the calendar", systemImage: "checkmark.circle")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if draft.lowConfidence {
                        Label("Hard to read: \u{201C}\(draft.rawText)\u{201D}", systemImage: "questionmark.circle")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
            }

            DisclosureGroup("Date and time", isExpanded: $expanded) {
                Toggle("All day", isOn: $draft.isAllDay)
                if draft.isAllDay {
                    DatePicker("Date", selection: $draft.start, displayedComponents: .date)
                } else {
                    DatePicker("Starts", selection: $draft.start)
                    DatePicker("Ends", selection: $draft.end, displayedComponents: .hourAndMinute)
                }
            }
            .font(.footnote)
        }
        .opacity(draft.include ? 1 : 0.55)
    }
}
