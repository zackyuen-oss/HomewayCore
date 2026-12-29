import Foundation
import WatchConnectivity
import HomewayCore

/// Watch side of the phone link: receives the profile, sends alerts for the
/// caregiver. v0 only works while the phone is in range (or later, when the
/// queued message is delivered). A backend is needed for real caregiver alerts.
final class WatchConnectivityBridge: NSObject, WCSessionDelegate {
    var onProfile: ((WearerProfile) -> Void)?

    func activate() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    func sendAlert(level: AlertLevel, text: String, urgent: Bool) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        let payload: [String: Any] = [
            ConnectivityKeys.alertLevel: level.rawValue,
            ConnectivityKeys.alertText: text,
            ConnectivityKeys.alertUrgent: urgent
        ]
        let session = WCSession.default
        if session.isReachable {
            session.sendMessage(payload, replyHandler: nil, errorHandler: nil)
        } else {
            session.transferUserInfo(payload)   // queued, delivered when possible
        }
    }

    // MARK: WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        if let profile = decode(session.receivedApplicationContext) {
            onProfile?(profile)
        }
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        if let profile = decode(applicationContext) {
            onProfile?(profile)
        }
    }

    private func decode(_ context: [String: Any]) -> WearerProfile? {
        guard let data = context[ConnectivityKeys.profile] as? Data else { return nil }
        return try? JSONDecoder().decode(WearerProfile.self, from: data)
    }
}
