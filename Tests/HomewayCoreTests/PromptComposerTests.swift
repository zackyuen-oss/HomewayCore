import XCTest
@testable import HomewayCore

final class PromptComposerTests: XCTestCase {
    func testEveryTemplateRendersWithoutPlaceholders() {
        for kind in PromptKind.allCases {
            for level in SupportLevel.allCases {
                for variant in 0..<3 {
                    let text = PromptComposer.message(
                        kind: kind, level: level,
                        wearerName: "Anna", caregiverName: "Sam", variant: variant
                    )
                    XCTAssertFalse(text.contains("{"), "\(kind) \(level) \(variant): \(text)")
                    XCTAssertFalse(text.isEmpty)
                }
            }
        }
    }

    func testMissingNamesFallBackGracefully() {
        for kind in PromptKind.allCases {
            for level in SupportLevel.allCases {
                let text = PromptComposer.message(kind: kind, level: level, wearerName: "", caregiverName: "")
                XCTAssertFalse(text.contains("{"), "\(kind) \(level): \(text)")
                XCTAssertTrue(text.first?.isUppercase ?? false, "\(kind) \(level): \(text)")
            }
        }
    }

    func testLateMessageMentionsTheTime() {
        let text = PromptComposer.message(kind: .lateAndFar, level: .middle, wearerName: "Anna", caregiverName: "Sam")
        XCTAssertTrue(text.lowercased().contains("late"))
    }

    func testVariantsRotateTheWording() {
        let a = PromptComposer.message(kind: .lateAndFar, level: .early, wearerName: "Anna", caregiverName: "Sam", variant: 0)
        let b = PromptComposer.message(kind: .lateAndFar, level: .early, wearerName: "Anna", caregiverName: "Sam", variant: 1)
        XCTAssertNotEqual(a, b)
    }

    func testStayPutUsesCaregiverName() {
        let text = PromptComposer.message(kind: .stayPut, level: .advanced, wearerName: "Anna", caregiverName: "Sam")
        XCTAssertTrue(text.contains("Sam"))
    }

    func testNaturalPhrases() {
        XCTAssertEqual(NaturalPhrase.walkTime(meters: 80), "about 1 minute")
        XCTAssertEqual(NaturalPhrase.walkTime(meters: 800), "about 10 minutes")
        XCTAssertEqual(NaturalPhrase.distance(meters: 254), "250 m")
        XCTAssertEqual(NaturalPhrase.distance(meters: 1234), "1.2 km")
    }

    func testHaversineDistanceIsSensible() {
        let a = Coordinate(latitude: 43.6500, longitude: -79.3800)
        let b = Coordinate(latitude: 43.6590, longitude: -79.3800)
        XCTAssertEqual(a.distance(to: b), 1000, accuracy: 10)
        XCTAssertEqual(a.distance(to: a), 0, accuracy: 0.001)
    }
}
