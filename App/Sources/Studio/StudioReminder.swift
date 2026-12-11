import SwiftUI
import UserNotifications

@MainActor enum StudioReminder {
    private static let prefix = "studio.lulu.check-in."
    static func identifier(_ owner: String) -> String { prefix + owner }
    static func authorized(_ status: UNAuthorizationStatus) -> Bool { [.authorized, .provisional, .ephemeral].contains(status) }

    static func reconcile(_ library: StudioLibrary) async {
        let owner = library.actorID
        let center = UNUserNotificationCenter.current()
        let requests = await center.pendingNotificationRequests()
        let delivered = await center.deliveredNotifications()
        guard owner == library.actorID, !Task.isCancelled else { return }
        let keep = owner.flatMap { library.mine.preference("dailyReminder") ? identifier($0) : nil }
        center.removePendingNotificationRequests(withIdentifiers: requests.map(\.identifier).filter { $0.hasPrefix(prefix) && $0 != keep })
        center.removeDeliveredNotifications(withIdentifiers: delivered.map(\.request.identifier).filter { $0.hasPrefix(prefix) && $0 != keep })
        guard let id = keep, !requests.contains(where: { $0.identifier == id }) else { return }
        let settings = await center.notificationSettings()
        guard authorized(settings.authorizationStatus), library.actorID == owner, library.mine.preference("dailyReminder"), !Task.isCancelled else { return }
        let content = UNMutableNotificationContent()
        content.title = "Daily check-in"; content.body = "Your listening journal is ready for today’s check-in."
        content.sound = .default
        var time = DateComponents(); time.hour = 20; time.minute = 0
        let trigger = UNCalendarNotificationTrigger(dateMatching: time, repeats: true)
        do {
            try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
            if library.actorID != owner || !library.mine.preference("dailyReminder") {
                center.removePendingNotificationRequests(withIdentifiers: [id])
            }
        } catch { if library.actorID == owner { library.notice = "The reminder could not be scheduled. Open Notifications to retry." } }
    }
}

struct ReminderPage: View {
    @EnvironmentObject private var library: StudioLibrary
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @State private var permission = UNAuthorizationStatus.notDetermined
    @State private var showSettings = false
    @State private var scheduled = false
    @State private var busy = false
    private var description: String {
        switch permission {
        case .authorized: return "Notifications allowed"
        case .provisional, .ephemeral: return "Limited notification access"
        case .notDetermined: return "Permission has not been requested"
        default: return "Notifications are off in iOS"
        }
    }
    var body: some View {
        Page("Notifications") {
            Text(description).font(.headline)
            if showSettings && permission == .denied {
                ActionLink("Open iOS settings") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
            }
            let opted = library.mine.preference("dailyReminder")
            PreferenceLine(title: "Daily check-in reminder", enabled: opted) { set(!opted) }.disabled(busy)
            Text(scheduled && StudioReminder.authorized(permission) ? "Scheduled for 8 PM in your time zone." : "Get a daily reminder at 8 PM in your time zone.").hint()
            if opted && !scheduled { ActionLink("Retry scheduling") { set(true) }.disabled(busy) }
        }.task { await refresh() }
        .onChange(of: phase) { _, next in if next == .active { Task { await refresh() } } }
    }
    private func set(_ enabled: Bool) {
        guard let scope = library.actorID else { return }
        showSettings = false
        busy = true
        Task {
            defer { busy = false }
            let center = UNUserNotificationCenter.current()
            if enabled {
                do {
                    let settings = await center.notificationSettings()
                    if settings.authorizationStatus == .notDetermined { _ = try await center.requestAuthorization(options: [.alert, .sound]) }
                    let updated = await center.notificationSettings()
                    guard scope == library.actorID else { return }
                    guard StudioReminder.authorized(updated.authorizationStatus) else {
                        permission = updated.authorizationStatus
                        showSettings = settings.authorizationStatus == .denied && updated.authorizationStatus == .denied
                        return
                    }
                } catch { if scope == library.actorID { library.notice = "Notification permission could not be read." }; return }
            }
            guard scope == library.actorID, library.setPreference("dailyReminder", enabled) else { return }
            await StudioReminder.reconcile(library)
            await refresh()
        }
    }
    private func refresh() async {
        guard let owner = library.actorID else { return }
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        let requests = await center.pendingNotificationRequests()
        guard library.actorID == owner, !Task.isCancelled else { return }
        permission = settings.authorizationStatus
        scheduled = requests.contains { $0.identifier == StudioReminder.identifier(owner) }
    }
}
