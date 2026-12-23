import SwiftUI

@main
struct DingYueApp: App {
    @StateObject private var store = SubscriptionStore()
    @StateObject private var notifications = NotificationManager.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(notifications)
                .task {
                    if notifications.authorizationStatus == .notDetermined {
                        _ = await notifications.requestPermission()
                    }
                    store.syncNotifications()
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        Task { await notifications.refreshAuthorizationStatus() }
                        store.syncNotifications()
                    }
                }
        }
    }
}
