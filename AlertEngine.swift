import Foundation

public enum AlertLevel: Int, Codable, Comparable, Sendable {
    case normal = 0
    case notice
    case guide
    case urgent

    public static func < (lhs: AlertLevel, rhs: AlertLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

public enum Trigger: String, Codable, CaseIterable, Sendable {
    case wearerAskedForHelp
    case lowBatteryOutside
    case stopped
    case noResponse
    case weakSignal
    case farBeyondOuterZone
    case lateAndAway
    case dark
    case outsideOuterZone
    case movingAway
    case leftInnerZone

    /// Most important first. Used to pick the message when several triggers apply.
    public static let priority: [Trigger] = [
        .wearerAskedForHelp, .lowBatteryOutside, .stopped, .noResponse, .weakSignal,
        .farBeyondOuterZone, .lateAndAway, .dark, .outsideOuterZone, .movingAway, .leftInnerZone
    ]
}

/// Timing and behaviour that depend on the support level (spec section 3).
public struct LevelPolicy: Equatable, Sendable {
    /// Seconds without moving (outside the inner zone) before a check-in.
    public var stopSeconds: TimeInterval
    /// Seconds without a response to a prompt before escalating.
    public var noResponseSeconds: TimeInterval
    /// Lowest alert level that notifies the caregiver.
    public var notifyFrom: AlertLevel
    /// Whether guidance starts without the wearer saying yes.
    public var autoStartsGuidance: Bool

    public static func policy(for level: SupportLevel) -> LevelPolicy {
        switch level {
        case .early:
            return LevelPolicy(stopSeconds: 600, noResponseSeconds: 120, notifyFrom: .guide, autoStartsGuidance: false)
        case .middle:
            return LevelPolicy(stopSeconds: 300, noResponseSeconds: 90, notifyFrom: .notice, autoStartsGuidance: true)
        case .advanced:
            return LevelPolicy(stopSeconds: 120, noResponseSeconds: 60, notifyFrom: .notice, autoStartsGuidance: true)
        }
    }
}

/// A snapshot of the situation, assembled by the watch each time location updates.
public struct AlertContext: Sendable {
    public var now: Date
    public var location: Coordinate
    public var horizontalAccuracy: Double
    public var previousDistanceFromHome: Double?
    public var stationarySeconds: TimeInterval
    public var unansweredPromptSeconds: TimeInterval?
    public var batteryFraction: Double
    public var isDark: Bool
    public var helpRequested: Bool

    public init(
        now: Date,
        location: Coordinate,
        horizontalAccuracy: Double = 10,
        previousDistanceFromHome: Double? = nil,
        stationarySeconds: TimeInterval = 0,
        unansweredPromptSeconds: TimeInterval? = nil,
        batteryFraction: Double = 1,
        isDark: Bool = false,
        helpRequested: Bool = false
    ) {
        self.now = now
        self.location = location
        self.horizontalAccuracy = horizontalAccuracy
        self.previousDistanceFromHome = previousDistanceFromHome
        self.stationarySeconds = stationarySeconds
        self.unansweredPromptSeconds = unansweredPromptSeconds
        self.batteryFraction = batteryFraction
        self.isDark = isDark
        self.helpRequested = helpRequested
    }
}

public struct AlertDecision: Equatable, Sendable {
    public var level: AlertLevel
    /// Sorted: highest level first, then by `Trigger.priority`.
    public var triggers: [Trigger]
    public var distanceFromHome: Double
    /// Guidance should start now without the wearer asking.
    public var autoStartGuidance: Bool
    /// Ask the wearer if they want guidance (used when not auto-starting).
    public var offerGuidance: Bool
    /// Tell the wearer to stay where they are instead of walking.
    public var stayPut: Bool
    public var notifyCaregiver: Bool
    public var notifyUrgently: Bool
}

/// Pure decision logic. No location, audio or UI code, so it is easy to test.
public struct AlertEngine: Sendable {
    public var profile: WearerProfile
    public var calendar: Calendar

    public init(profile: WearerProfile, calendar: Calendar = .current) {
        self.profile = profile
        self.calendar = calendar
    }

    public func evaluate(_ context: AlertContext) -> AlertDecision {
        let policy = LevelPolicy.policy(for: profile.level)
        let zones = profile.zones
        let distance = zones.home.distance(to: context.location)

        var found: [Trigger: AlertLevel] = [:]
        func add(_ trigger: Trigger, _ level: AlertLevel) {
            found[trigger] = max(found[trigger] ?? .normal, level)
        }

        if context.helpRequested { add(.wearerAskedForHelp, .urgent) }

        if distance > zones.innerRadius {
            add(.leftInnerZone, .notice)
            if distance > zones.outerRadius { add(.outsideOuterZone, .guide) }
            if distance > zones.outerRadius * 2 { add(.farBeyondOuterZone, .urgent) }
            if isLate(context.now) { add(.lateAndAway, .notice) }
            if context.isDark { add(.dark, .notice) }
            if let previous = context.previousDistanceFromHome, distance - previous > 15 {
                add(.movingAway, .notice)
            }
            if context.stationarySeconds >= policy.stopSeconds * 2 {
                add(.stopped, .urgent)
            } else if context.stationarySeconds >= policy.stopSeconds {
                add(.stopped, .guide)
            }
            if let unanswered = context.unansweredPromptSeconds, unanswered >= policy.noResponseSeconds {
                add(.noResponse, distance > zones.outerRadius ? .urgent : .guide)
            }
            if context.batteryFraction < 0.15 { add(.lowBatteryOutside, .urgent) }
            if context.horizontalAccuracy > 150 { add(.weakSignal, .guide) }
        }

        let level = found.values.max() ?? .normal
        let order = Trigger.priority
        let triggers = found.keys.sorted { a, b in
            let la = found[a] ?? .normal
            let lb = found[b] ?? .normal
            if la != lb { return la > lb }
            return (order.firstIndex(of: a) ?? 0) < (order.firstIndex(of: b) ?? 0)
        }

        let stayPut = found[.stopped] == .urgent
            || found[.weakSignal] != nil
            || found[.wearerAskedForHelp] != nil
            || (found[.lowBatteryOutside] != nil && profile.level == .advanced)

        let autoStart = level >= .guide && policy.autoStartsGuidance && !stayPut
        let offer = level >= .notice && !autoStart && !stayPut
        let notify = level >= policy.notifyFrom
        let notifyUrgently = level == .urgent || (profile.level == .advanced && level >= .notice)

        return AlertDecision(
            level: level,
            triggers: triggers,
            distanceFromHome: distance,
            autoStartGuidance: autoStart,
            offerGuidance: offer,
            stayPut: stayPut,
            notifyCaregiver: notify,
            notifyUrgently: notifyUrgently
        )
    }

    /// "Late" from the caregiver's set time until 5 a.m.
    func isLate(_ date: Date) -> Bool {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let minutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        return minutes >= profile.lateMinutesSinceMidnight || minutes < 5 * 60
    }
}
