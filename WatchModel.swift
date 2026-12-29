import SwiftUI
import CoreLocation
import WatchKit
import HomewayCore

/// Ties everything together on the watch: location in, alert decision,
/// automatic prompts and guidance out, caregiver alert sent to the phone.
@MainActor
final class WatchModel: ObservableObject {
    @Published private(set) var profile: WearerProfile?
    @Published private(set) var statusText = "Open HomeWay on your iPhone to set up."
    @Published private(set) var message: String?
    @Published private(set) var awaitingResponse = false
    @Published private(set) var lastDecision: AlertDecision?

    let guidance = GuidanceController()

    private let locationService = LocationService()
    private let speaker = Speaker()
    private let bridge = WatchConnectivityBridge()
    private let profileKey = "wearerProfile.v1"
    private var trackingTask: Task<Void, Never>?

    private var lastLocation: CLLocation?
    private var lastMovedCoordinate: Coordinate?
    private var lastMovedAt = Date()
    private var previousDistance: Double?
    private var promptSentAt: Date?
    private var lastPromptAt: Date?
    private var lastCaregiverNotifyAt: Date?
    private var snoozeUntil: Date?
    private var promptCount = 0
    private var helpRequested = false

    // MARK: Lifecycle

    func start() {
        guard trackingTask == nil else { return }
        loadSavedProfile()
        WKInterfaceDevice.current().isBatteryMonitoringEnabled = true

        bridge.onProfile = { [weak self] newProfile in
            Task { @MainActor in self?.apply(profile: newProfile) }
        }
        bridge.activate()
        locationService.requestAuthorization()

        trackingTask = Task {
            for await location in locationService.updates() {
                handle(location)
            }
        }
    }

    private func loadSavedProfile() {
        if let data = UserDefaults.standard.data(forKey: profileKey),
           let saved = try? JSONDecoder().decode(WearerProfile.self, from: data) {
            profile = saved
            statusText = "Ready."
        }
    }

    private func apply(profile newProfile: WearerProfile) {
        profile = newProfile
        statusText = "Ready."
        if let data = try? JSONEncoder().encode(newProfile) {
            UserDefaults.standard.set(data, forKey: profileKey)
        }
    }

    // MARK: Wearer actions

    /// "Take me home": tapped, or later by voice.
    func takeMeHome() {
        awaitingResponse = false
        promptSentAt = nil
        snoozeUntil = nil
        beginGuidance()
    }

    /// "No, I'm fine": pause ordinary prompts for a while but keep watching.
    func imFine() {
        awaitingResponse = false
        promptSentAt = nil
        snoozeUntil = Date().addingTimeInterval(300)
        message = nil
    }

    func requestHelp() {
        helpRequested = true
        if let lastLocation { handle(lastLocation) }
    }

    func stopGuidance() {
        guidance.stop()
        speaker.stop()
    }

    // MARK: Location handling

    private func handle(_ location: CLLocation) {
        guard let profile else { return }
        lastLocation = location
        let now = Date()
        let coordinate = Coordinate(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude)
        let distance = profile.zones.home.distance(to: coordinate)

        // Count as "stopped" when the wearer has not moved more than 15 m.
        if let anchor = lastMovedCoordinate {
            if anchor.distance(to: coordinate) > 15 {
                lastMovedCoordinate = coordinate
                lastMovedAt = now
            }
        } else {
            lastMovedCoordinate = coordinate
            lastMovedAt = now
        }

        // Guidance progress and arrival.
        if guidance.isActive, let event = guidance.update(with: coordinate) {
            switch event {
            case .nextInstruction(let text):
                message = text
                speaker.speak(text)
            case .arrived:
                finishArrival(profile: profile)
            }
        }

        let battery = WKInterfaceDevice.current().batteryLevel
        let context = AlertContext(
            now: now,
            location: coordinate,
            horizontalAccuracy: location.horizontalAccuracy,
            previousDistanceFromHome: previousDistance,
            stationarySeconds: now.timeIntervalSince(lastMovedAt),
            unansweredPromptSeconds: promptSentAt.map { now.timeIntervalSince($0) },
            batteryFraction: battery < 0 ? 1 : Double(battery),
            isDark: false,   // TODO: sunrise/sunset for the location
            helpRequested: helpRequested
        )
        let decision = AlertEngine(profile: profile).evaluate(context)
        let previousLevel = lastDecision?.level ?? .normal
        lastDecision = decision
        previousDistance = distance
        statusText = statusLine(for: decision)

        if decision.level == .normal {
            promptSentAt = nil
            awaitingResponse = false
            helpRequested = false
            snoozeUntil = nil
            promptCount = 0
            lastPromptAt = nil
            if !guidance.isActive { message = nil }
            return
        }

        let escalated = decision.level > previousLevel
        let interval = repeatInterval(for: decision.level)
        let due = lastPromptAt.map { now.timeIntervalSince($0) >= interval } ?? true
        let snoozed = snoozeUntil.map { now < $0 } ?? false

        if (escalated || due) && !(snoozed && decision.level < .guide) && !guidance.isActive {
            deliverPrompt(decision, profile: profile, at: now)
        }

        let notifyDue = lastCaregiverNotifyAt.map { now.timeIntervalSince($0) >= 300 } ?? true
        if decision.notifyCaregiver && (escalated || notifyDue) {
            notifyCaregiver(decision, profile: profile, at: now)
        }
    }

    // MARK: Prompts

    private func repeatInterval(for level: AlertLevel) -> TimeInterval {
        switch level {
        case .normal, .notice: return 300
        case .guide: return 90
        case .urgent: return 60
        }
    }

    private func deliverPrompt(_ decision: AlertDecision, profile: WearerProfile, at now: Date) {
        guard let kind = PromptComposer.kind(for: decision) else { return }
        let text = PromptComposer.message(
            kind: kind,
            level: profile.level,
            wearerName: profile.wearerName,
            caregiverName: profile.caregiverName,
            variant: promptCount
        )
        promptCount += 1
        lastPromptAt = now
        if promptSentAt == nil { promptSentAt = now }
        awaitingResponse = true
        message = text

        WKInterfaceDevice.current().play(.notification)
        speaker.speak(text)

        if decision.autoStartGuidance && !guidance.isActive {
            beginGuidance()
        }
    }

    private func beginGuidance() {
        guard let profile, let location = lastLocation else { return }
        let start = Coordinate(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude)
        Task {
            switch await guidance.start(from: start, to: profile.zones.home) {
            case .started(let first):
                awaitingResponse = false
                promptSentAt = nil
                message = first
                speaker.speak(first)
            case .failed:
                let text = PromptComposer.message(
                    kind: .stayPut,
                    level: profile.level,
                    wearerName: profile.wearerName,
                    caregiverName: profile.caregiverName
                )
                message = text
                speaker.speak(text)
                if let decision = lastDecision {
                    notifyCaregiver(decision, profile: profile, at: Date(), extra: "Could not find a walking route.")
                }
            }
        }
    }

    private func finishArrival(profile: WearerProfile) {
        let text = PromptComposer.message(
            kind: .arrived, level: profile.level,
            wearerName: profile.wearerName, caregiverName: profile.caregiverName
        )
        message = text
        awaitingResponse = false
        promptSentAt = nil
        speaker.speak(text)
        WKInterfaceDevice.current().play(.success)
        let who = profile.wearerName.isEmpty ? "Your person" : profile.wearerName
        bridge.sendAlert(level: .normal, text: "\(who) is home safe.", urgent: false)
    }

    // MARK: Caregiver alert (v0: relayed through the phone)

    private func notifyCaregiver(_ decision: AlertDecision, profile: WearerProfile, at now: Date, extra: String? = nil) {
        lastCaregiverNotifyAt = now
        let who = profile.wearerName.isEmpty ? "Your person" : profile.wearerName
        var text = "\(who) is about \(NaturalPhrase.distance(meters: decision.distanceFromHome)) from home."
        if decision.stayPut { text += " Asked to stay where they are." }
        if decision.autoStartGuidance { text += " Guiding them home." }
        if let extra { text += " \(extra)" }
        bridge.sendAlert(level: decision.level, text: text, urgent: decision.notifyUrgently)
    }

    private func statusLine(for decision: AlertDecision) -> String {
        switch decision.level {
        case .normal: return "You're at home."
        case .notice: return "You're out."
        case .guide, .urgent: return guidance.isActive ? "Going home." : "Let's get home."
        }
    }
}
