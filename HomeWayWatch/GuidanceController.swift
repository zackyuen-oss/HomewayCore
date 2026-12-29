import Foundation
import CoreLocation
import MapKit
import HomewayCore

/// Walking directions home, turned into one short spoken step at a time.
///
/// v0 limits: uses Apple's instruction text as it is (no simplifying yet), has
/// no re-routing after a wrong turn, and does not yet prefer signalled crossings.
@MainActor
final class GuidanceController: ObservableObject {
    enum StartResult {
        case started(firstInstruction: String)
        case failed
    }

    enum Event {
        case nextInstruction(String)
        case arrived
    }

    private struct Step {
        let instruction: String
        let end: Coordinate
    }

    @Published private(set) var isActive = false
    @Published private(set) var currentInstruction: String?
    @Published private(set) var remainingText: String?

    private var steps: [Step] = []
    private var index = 0
    private var home: Coordinate?

    private let arrivalRadius = 40.0   // metres from home counts as arrived
    private let stepRadius = 25.0      // metres from a step's end moves to the next step

    func start(from start: Coordinate, to destination: Coordinate) async -> StartResult {
        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(
            latitude: start.latitude, longitude: start.longitude)))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(
            latitude: destination.latitude, longitude: destination.longitude)))
        request.transportType = .walking

        do {
            let response = try await MKDirections(request: request).calculate()
            guard let route = response.routes.first else { return .failed }

            let parsed: [Step] = route.steps.compactMap { step in
                let count = step.polyline.pointCount
                guard count > 0 else { return nil }
                let last = step.polyline.points()[count - 1].coordinate
                return Step(
                    instruction: step.instructions,
                    end: Coordinate(latitude: last.latitude, longitude: last.longitude)
                )
            }
            guard !parsed.isEmpty else { return .failed }

            steps = parsed
            index = 0
            home = destination
            isActive = true
            let minutes = max(1, Int((route.expectedTravelTime / 60).rounded()))
            remainingText = "\(minutes) min to home"
            let first = spokenText(at: 0)
            currentInstruction = first
            return .started(firstInstruction: first)
        } catch {
            print("HomeWay: route error: \(error)")
            return .failed
        }
    }

    /// Call with each new location. Returns something to say when the step
    /// changes or the wearer arrives.
    func update(with coordinate: Coordinate) -> Event? {
        guard isActive, let home else { return nil }
        if coordinate.distance(to: home) <= arrivalRadius {
            stop()
            return .arrived
        }
        guard index < steps.count else { return nil }
        if coordinate.distance(to: steps[index].end) <= stepRadius {
            index += 1
            guard index < steps.count else { return nil }   // last leg: wait for arrival
            let text = spokenText(at: index)
            currentInstruction = text
            return .nextInstruction(text)
        }
        return nil
    }

    func stop() {
        isActive = false
        currentInstruction = nil
        remainingText = nil
        steps = []
        index = 0
        home = nil
    }

    private func spokenText(at i: Int) -> String {
        let text = steps[i].instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { return text }
        return i == 0 ? "Let's start walking home." : "Keep walking."
    }
}
