import CoreLocation

/// Streams location updates, and keeps them coming while the app is in the
/// background (watchOS 10 or later).
///
/// RISK TO TEST FIRST: how long watchOS keeps delivering updates with the wrist
/// down, and the battery cost over a full day. If it is not reliable enough,
/// the fallback is an HKWorkoutSession (walking) to keep the app running.
final class LocationService {
    private let manager = CLLocationManager()
    private var backgroundSession: CLBackgroundActivitySession?

    func requestAuthorization() {
        manager.requestWhenInUseAuthorization()
    }

    func updates() -> AsyncStream<CLLocation> {
        AsyncStream { continuation in
            let task = Task {
                self.backgroundSession = CLBackgroundActivitySession()
                do {
                    for try await update in CLLocationUpdate.liveUpdates() {
                        if let location = update.location {
                            continuation.yield(location)
                        }
                    }
                } catch {
                    print("HomeWay: location stream ended: \(error)")
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in
                task.cancel()
                self.backgroundSession?.invalidate()
                self.backgroundSession = nil
            }
        }
    }
}
