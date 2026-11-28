import PhotosUI
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var calendarService: CalendarService

    @AppStorage("calendarID") private var calendarID = ""
    @AppStorage("model") private var model = SettingsView.defaultModel

    @State private var month = Calendar.current.component(.month, from: Date())
    @State private var year = Calendar.current.component(.year, from: Date())

    @State private var showScanner = false
    @State private var showSettings = false
    @State private var photoItem: PhotosPickerItem?

    @State private var isWorking = false
    @State private var errorMessage: String?
    @State private var drafts: [DraftEvent] = []
    @State private var headerWarning: String?
    @State private var showReview = false

    private var years: [Int] {
        let current = Calendar.current.component(.year, from: Date())
        return Array((current - 1)...(current + 2))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Month", selection: $month) {
                        ForEach(1...12, id: \.self) { Text(Calendar.current.monthSymbols[$0 - 1]).tag($0) }
                    }
                    Picker("Year", selection: $year) {
                        ForEach(years, id: \.self) { Text(String($0)).tag($0) }
                    }
                } header: {
                    Text("Planner page")
                } footer: {
                    Text("Pick the month shown on the page you're scanning.")
                }

                Section("Add events to") {
                    if calendarService.authorized {
                        Picker("Calendar", selection: $calendarID) {
                            Text("Choose…").tag("")
                            ForEach(calendarService.calendars, id: \.calendarIdentifier) { calendar in
                                Text("\(calendar.title) (\(calendar.source.title))").tag(calendar.calendarIdentifier)
                            }
                        }
                    } else {
                        Button("Allow calendar access") {
                            Task { await calendarService.requestAccess() }
                        }
                    }
                }

                Section {
                    Button {
                        showScanner = true
                    } label: {
                        Label("Scan planner page", systemImage: "doc.viewfinder")
                    }
                    .disabled(!ScannerView.isSupported)

                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label("Choose a photo", systemImage: "photo")
                    }
                } footer: {
                    Text("Scanning the same page again later is fine. Entries already on the calendar are skipped.")
                }
                .disabled(isWorking || calendarService.calendar(withID: calendarID) == nil)
            }
            .navigationTitle("Planner Scan")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                }
            }
            .overlay {
                if isWorking {
                    ProgressView("Reading the page…")
                        .padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
            .navigationDestination(isPresented: $showReview) {
                ReviewView(drafts: drafts, calendarID: calendarID, warning: headerWarning)
            }
            .fullScreenCover(isPresented: $showScanner) {
                ScannerView { pages in Task { await process(pages) } }
                    .ignoresSafeArea()
            }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        await process([image])
                    } else {
                        errorMessage = "Couldn't load that photo."
                    }
                    photoItem = nil
                }
            }
            .alert("Something went wrong", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func process(_ images: [UIImage]) async {
        guard !images.isEmpty else { return }
        let key = KeychainStore.get(SettingsView.apiKeyName)
        guard !key.isEmpty else {
            errorMessage = "Add your Anthropic API key in Settings first."
            return
        }
        guard let calendar = calendarService.calendar(withID: calendarID) else {
            errorMessage = "Choose a calendar first."
            return
        }

        isWorking = true
        defer { isWorking = false }

        do {
            let result = try await PlannerReader(apiKey: key, model: model)
                .read(images: images, month: month, year: year)

            var built = DraftBuilder.make(from: result, month: month, year: year)
            for index in built.indices
            where calendarService.exists(title: built[index].title, on: built[index].start, in: calendar) {
                built[index].isDuplicate = true
                built[index].include = false
            }

            headerWarning = nil
            if let pageMonth = result.month, (1...12).contains(pageMonth),
               pageMonth != month || (result.year ?? year) != year {
                let name = Calendar.current.monthSymbols[pageMonth - 1]
                let chosen = Calendar.current.monthSymbols[month - 1]
                headerWarning = "The page looks like \(name) \(result.year ?? year), but you picked \(chosen) \(year). Dates below use your pick."
            }

            if built.isEmpty {
                errorMessage = "No handwritten entries were found on that page."
            } else {
                drafts = built
                showReview = true
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
