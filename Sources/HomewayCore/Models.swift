import Foundation

/// A plain latitude/longitude pair. The core package avoids CoreLocation so the
/// logic can be unit-tested anywhere (including `swift test` on a Mac).
public struct Coordinate: Codable, Equatable, Hashable, Sendable {
    public var latitude: Double
    public var longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    /// Great-circle distance in metres (haversine formula).
    public func distance(to other: Coordinate) -> Double {
        let earthRadius = 6_371_000.0
        let dLat = (other.latitude - latitude) * .pi / 180
        let dLon = (other.longitude - longitude) * .pi / 180
        let lat1 = latitude * .pi / 180
        let lat2 = other.latitude * .pi / 180
        let a = sin(dLat / 2) * sin(dLat / 2)
            + cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * earthRadius * asin(min(1, sqrt(a)))
    }
}

/// How much support the wearer needs. Chosen by the caregiver (ideally with the
/// care team). The app never diagnoses or detects a stage.
public enum SupportLevel: String, Codable, CaseIterable, Identifiable, Sendable {
    case early
    case middle
    case advanced

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .early: return "A: Early"
        case .middle: return "B: Middle"
        case .advanced: return "C: Advanced"
        }
    }

    public var summary: String {
        switch self {
        case .early:
            return "Mostly independent. Gentle prompts with a choice; caregiver told when the walk continues."
        case .middle:
            return "Frequent confusion. Guidance starts automatically; caregiver told on first exit."
        case .advanced:
            return "High support. Short reassurance, stay-put messages; caregiver told immediately."
        }
    }
}

/// Home plus the inner ("notice") and outer ("guide") radii, in metres.
public struct ZoneConfig: Codable, Equatable, Sendable {
    public var home: Coordinate
    public var innerRadius: Double
    public var outerRadius: Double

    public init(home: Coordinate, innerRadius: Double, outerRadius: Double) {
        self.home = home
        self.innerRadius = innerRadius
        self.outerRadius = outerRadius
    }

    /// Starting points from the spec (section 3). Validate in the pilot.
    public static func defaults(home: Coordinate, level: SupportLevel) -> ZoneConfig {
        switch level {
        case .early: return ZoneConfig(home: home, innerRadius: 300, outerRadius: 1000)
        case .middle: return ZoneConfig(home: home, innerRadius: 200, outerRadius: 500)
        case .advanced: return ZoneConfig(home: home, innerRadius: 50, outerRadius: 150)
        }
    }
}

/// Everything the watch needs to know about the wearer. Set on the iPhone and
/// sent to the watch.
public struct WearerProfile: Codable, Equatable, Sendable {
    public static let defaultLateMinutes = 17 * 60 + 30

    public var wearerName: String
    public var caregiverName: String
    public var caregiverPhone: String
    public var level: SupportLevel
    public var zones: ZoneConfig
    /// Minutes after midnight from which a walk counts as "late".
    public var lateMinutesSinceMidnight: Int

    public init(
        wearerName: String,
        caregiverName: String,
        caregiverPhone: String,
        level: SupportLevel,
        zones: ZoneConfig,
        lateMinutesSinceMidnight: Int = WearerProfile.defaultLateMinutes
    ) {
        self.wearerName = wearerName
        self.caregiverName = caregiverName
        self.caregiverPhone = caregiverPhone
        self.level = level
        self.zones = zones
        self.lateMinutesSinceMidnight = lateMinutesSinceMidnight
    }
}

/// Keys used when the phone and watch exchange data over WatchConnectivity.
public enum ConnectivityKeys {
    public static let profile = "profile"
    public static let alertLevel = "alertLevel"
    public static let alertText = "alertText"
    public static let alertUrgent = "alertUrgent"
}
