import Foundation
import HomewayCore

/// Keeps the caregiver's setup on the phone. v0 uses UserDefaults; move to
/// CloudKit later so several caregivers can share one profile.
final class ProfileStore: ObservableObject {
    @Published private(set) var profile: WearerProfile?
    private let key = "wearerProfile.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode(WearerProfile.self, from: data) {
            profile = saved
        }
    }

    func save(_ newProfile: WearerProfile) {
        profile = newProfile
        if let data = try? JSONEncoder().encode(newProfile) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
