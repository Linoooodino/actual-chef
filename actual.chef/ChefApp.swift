import SwiftUI
import SwiftData
import UserNotifications

@main
struct ChefApp: App {
    @UIApplicationDelegateAdaptor private var appDelegate: ChefAppDelegate

    var body: some Scene {
        WindowGroup { RootView() }
            .modelContainer(ChefStore.container)
    }
}

/// Opens the Shop tab when the "You're at your supermarket" notification is tapped.
final class ChefAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        if let tab = response.notification.request.content.userInfo["tab"] as? String {
            UserDefaults.standard.set(tab, forKey: "lastTab")
        }
    }

    /// Show it even when Chef is open.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
