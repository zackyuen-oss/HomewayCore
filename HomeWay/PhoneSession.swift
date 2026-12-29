import Foundation
import UserNotifications
import WatchConnectivity
import HomewayCore

/// Phone side of the watch link: sends the profile to the watch and shows
/// alerts the watch sends back as local notifications.
///
/// v0 limitation: alerts only reach the phone while the watch can talk to it.
/// Caregivers who are elsewhere need a backend (CloudKit + push); see README.
final class PhoneSession: NSObject, ObservableObject, WCSessionDelegate {
    @Published var isWatchReachable = false
    @Published var lastAlertText: String?

    override init() {
        super.init()
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
        // Critical Alerts need a separate Apple entitlement; add later.
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// Sends the setup to the watch. Delivered the next time the watch is available.
    func send(_ profile: WearerProfile) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        do {
            let data = try JSONEncoder().encode(profile)
            try WCSession.default.updateApplicationContext([ConnectivityKeys.profile: data])
        } catch {
            print("HomeWay: could not send profile to watch: \(error)")
        }
    }

    // MARK: WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        DispatchQueue.main.async { self.isWatchReachable = session.isReachable }
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    func sessionReachabilityDidChange(_ session: WCSession) {
        DispatchQueue.main.async { self.isWatchReachable = session.isReachable }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        handleAlert(message)
    }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        handleAlert(userInfo)
    }

    private func handleAlert(_ payload: [String: Any]) {
        guard let text = payload[ConnectivityKeys.alertText] as? String else { return }
        let urgent = payload[ConnectivityKeys.alertUrgent] as? Bool ?? false

        let content = UNMutableNotificationContent()
        content.title = urgent ? "HomeWay: urgent" : "HomeWay"
        content.body = text
        content.sound = urgent ? .defaultCritical : .default
        content.interruptionLevel = urgent ? .timeSensitive : .active
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)

        DispatchQueue.main.async { self.lastAlertText = text }
    }
}
