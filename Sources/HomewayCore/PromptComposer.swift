import Foundation

public enum PromptKind: String, CaseIterable, Sendable {
    case lateAndFar
    case gettingDark
    case movingAway
    case outsideUsualArea
    case stopped
    case noResponse
    case lowBattery
    case stayPut
    case askedForHelp
    case nearlyHome
    case arrived
}

/// Turns an `AlertDecision` into short, calm, self-contained wording
/// (spec section 6). Wording is a starting point to test with caregivers.
public enum PromptComposer {

    /// Picks the message type for a decision, or nil when nothing needs saying.
    public static func kind(for decision: AlertDecision) -> PromptKind? {
        guard decision.level != .normal else { return nil }
        let triggers = decision.triggers
        if triggers.contains(.wearerAskedForHelp) { return .askedForHelp }
        if decision.stayPut { return .stayPut }
        let farOut = triggers.contains(.outsideOuterZone) || triggers.contains(.farBeyondOuterZone)
        if triggers.contains(.lateAndAway) && farOut { return .lateAndFar }
        for trigger in triggers {
            switch trigger {
            case .lowBatteryOutside: return .lowBattery
            case .stopped: return .stopped
            case .noResponse: return .noResponse
            case .weakSignal: return .stayPut
            case .lateAndAway: return .lateAndFar
            case .dark: return .gettingDark
            case .farBeyondOuterZone, .outsideOuterZone: return .outsideUsualArea
            case .movingAway, .leftInnerZone: return .movingAway
            case .wearerAskedForHelp: return .askedForHelp
            }
        }
        return nil
    }

    /// `variant` rotates the wording on repeats so prompts are not tuned out.
    public static func message(
        kind: PromptKind,
        level: SupportLevel,
        wearerName: String,
        caregiverName: String,
        variant: Int = 0
    ) -> String {
        let options = templates(for: kind, level: level)
        let template = options[abs(variant) % options.count]
        return render(template, wearerName: wearerName, caregiverName: caregiverName)
    }

    static func render(_ template: String, wearerName: String, caregiverName: String) -> String {
        let name = wearerName.trimmingCharacters(in: .whitespacesAndNewlines)
        let caregiver = caregiverName.trimmingCharacters(in: .whitespacesAndNewlines)
        var text = template.replacingOccurrences(of: "{caregiver}", with: caregiver.isEmpty ? "your family" : caregiver)
        if name.isEmpty {
            text = text.replacingOccurrences(of: " {name}", with: "")
            text = text.replacingOccurrences(of: "{name}, ", with: "")
            text = text.replacingOccurrences(of: "{name}", with: "")
        } else {
            text = text.replacingOccurrences(of: "{name}", with: name)
        }
        guard let first = text.first else { return text }
        return first.uppercased() + text.dropFirst()
    }

    static func templates(for kind: PromptKind, level: SupportLevel) -> [String] {
        switch (kind, level) {
        case (.lateAndFar, .early):
            return ["Hi {name}, it's getting late and you're quite far from home. Shall we head back?",
                    "{name}, it's late. Would you like me to help you get home?"]
        case (.lateAndFar, .middle):
            return ["Hi {name}, it's getting late. Let's walk home together. Turn around, and I'll show you the way.",
                    "It's getting late. Let's go home now. I'll guide you."]
        case (.lateAndFar, .advanced):
            return ["{name}, it's late. Let's go home. Stay with me, {caregiver} knows you're coming.",
                    "It's late. Let's go home. Walk with me."]

        case (.gettingDark, .early): return ["It's getting dark, {name}. Let's start heading home."]
        case (.gettingDark, .middle): return ["It's getting dark. Let's go home now. I'll guide you."]
        case (.gettingDark, .advanced): return ["It's dark. Let's go home. Walk with me."]

        case (.movingAway, .early): return ["You're walking away from home. Would you like directions back?"]
        case (.movingAway, .middle): return ["Home is the other way. Let's turn around."]
        case (.movingAway, .advanced): return ["This way, {name}. Let's go home."]

        case (.outsideUsualArea, .early): return ["This is further than your usual walk. Would you like to head home?"]
        case (.outsideUsualArea, .middle): return ["This is a long way from home. Let's go back now."]
        case (.outsideUsualArea, .advanced): return ["Let's go home now. I'll help."]

        case (.stopped, .early): return ["Are you okay, {name}? Tap if you're fine, or I can guide you home."]
        case (.stopped, .middle): return ["Let's keep going home. I'm here with you."]
        case (.stopped, .advanced): return ["Please stay where you are. {caregiver} is coming to you."]

        case (.noResponse, .early): return ["I'm still here, {name}. Let's get you home. Tap to start."]
        case (.noResponse, .middle): return ["Let's go home now. I'll guide you step by step."]
        case (.noResponse, .advanced): return ["{caregiver} is on the way. Please stay where you are."]

        case (.lowBattery, .early): return ["My battery is low. Let's head home now."]
        case (.lowBattery, .middle): return ["My battery is low. Let's go home now."]
        case (.lowBattery, .advanced): return ["Please stay where you are. {caregiver} is coming."]

        case (.stayPut, _):
            return ["Please stay where you are, {name}. {caregiver} is coming to you.",
                    "Stay right here. {caregiver} knows where you are."]
        case (.askedForHelp, _):
            return ["Help is coming, {name}. {caregiver} knows where you are. Please stay where you are."]

        case (.nearlyHome, .early): return ["You're nearly home. Keep going."]
        case (.nearlyHome, .middle): return ["Almost there. You're doing well."]
        case (.nearlyHome, .advanced): return ["Almost home. Well done."]

        case (.arrived, _): return ["You're home, {name}. Well done."]
        }
    }
}

/// Everyday phrasing for times and distances.
public enum NaturalPhrase {
    /// Rough walking speed for older adults: about 80 m per minute.
    public static func walkTime(meters: Double) -> String {
        let minutes = max(1, Int((meters / 80).rounded()))
        return minutes == 1 ? "about 1 minute" : "about \(minutes) minutes"
    }

    /// For caregivers, who prefer real numbers: "250 m" or "1.2 km".
    public static func distance(meters: Double) -> String {
        if meters < 1000 {
            let rounded = Int((meters / 10).rounded()) * 10
            return "\(max(rounded, 10)) m"
        }
        return String(format: "%.1f km", meters / 1000)
    }
}
