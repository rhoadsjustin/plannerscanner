import SwiftUI

@main
struct PlannerScanApp: App {
    @StateObject private var calendarService = CalendarService()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(calendarService)
        }
    }
}
