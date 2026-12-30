import SwiftUI
import UserNotifications

@main
struct KettlebellIntervalApp: App {
    init() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
    }

    var body: some Scene {
        WindowGroup {
            WorkoutTimerView()
        }
    }
}
