import XCTest
@testable import HomewayCore

final class AlertEngineTests: XCTestCase {
    private let home = Coordinate(latitude: 43.6500, longitude: -79.3800)

    private var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/Toronto")!
        return cal
    }

    private func date(hour: Int, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: hour, minute: minute))!
    }

    /// A point `meters` north of home.
    private func point(_ meters: Double) -> Coordinate {
        Coordinate(latitude: home.latitude + meters / 111_320, longitude: home.longitude)
    }

    private func engine(_ level: SupportLevel) -> AlertEngine {
        let profile = WearerProfile(
            wearerName: "Anna", caregiverName: "Sam", caregiverPhone: "555-0100",
            level: level, zones: .defaults(home: home, level: level)
        )
        return AlertEngine(profile: profile, calendar: calendar)
    }

    private func context(_ meters: Double, hour: Int = 12, _ tweak: (inout AlertContext) -> Void = { _ in }) -> AlertContext {
        var ctx = AlertContext(now: date(hour: hour), location: point(meters))
        tweak(&ctx)
        return ctx
    }

    func testInsideInnerZoneIsNormal() {
        let d = engine(.middle).evaluate(context(100))
        XCTAssertEqual(d.level, .normal)
        XCTAssertTrue(d.triggers.isEmpty)
        XCTAssertFalse(d.notifyCaregiver)
    }

    func testMiddleJustOutsideInnerZoneNotifiesWithoutAutoGuidance() {
        let d = engine(.middle).evaluate(context(250))
        XCTAssertEqual(d.level, .notice)
        XCTAssertTrue(d.notifyCaregiver)
        XCTAssertFalse(d.autoStartGuidance)
        XCTAssertTrue(d.offerGuidance)
    }

    func testMiddleBeyondOuterZoneAutoStartsGuidance() {
        let d = engine(.middle).evaluate(context(600))
        XCTAssertEqual(d.level, .guide)
        XCTAssertTrue(d.autoStartGuidance)
        XCTAssertFalse(d.stayPut)
    }

    func testEarlyBeyondOuterZoneOffersGuidanceInsteadOfStarting() {
        let d = engine(.early).evaluate(context(1200))
        XCTAssertEqual(d.level, .guide)
        XCTAssertFalse(d.autoStartGuidance)
        XCTAssertTrue(d.offerGuidance)
        XCTAssertTrue(d.notifyCaregiver)
    }

    func testEarlyJustOutsideInnerZoneDoesNotNotifyCaregiver() {
        let d = engine(.early).evaluate(context(350))
        XCTAssertEqual(d.level, .notice)
        XCTAssertFalse(d.notifyCaregiver)
    }

    func testAdvancedLeavingHomeNotifiesUrgently() {
        let d = engine(.advanced).evaluate(context(80))
        XCTAssertEqual(d.level, .notice)
        XCTAssertTrue(d.notifyCaregiver)
        XCTAssertTrue(d.notifyUrgently)
    }

    func testFarBeyondOuterZoneIsUrgent() {
        let d = engine(.middle).evaluate(context(1200))
        XCTAssertEqual(d.level, .urgent)
        XCTAssertTrue(d.triggers.contains(.farBeyondOuterZone))
    }

    func testHelpRequestIsUrgentAndStayPutEvenAtHome() {
        let d = engine(.middle).evaluate(context(10) { $0.helpRequested = true })
        XCTAssertEqual(d.level, .urgent)
        XCTAssertTrue(d.stayPut)
        XCTAssertEqual(d.triggers.first, .wearerAskedForHelp)
    }

    func testStoppedTwiceThePolicyThresholdIsUrgentStayPut() {
        let d = engine(.middle).evaluate(context(250) { $0.stationarySeconds = 600 })
        XCTAssertEqual(d.level, .urgent)
        XCTAssertTrue(d.stayPut)
        XCTAssertFalse(d.autoStartGuidance)
    }

    func testStoppedOnceIsACheckInNotStayPut() {
        let d = engine(.middle).evaluate(context(250) { $0.stationarySeconds = 320 })
        XCTAssertEqual(d.level, .guide)
        XCTAssertFalse(d.stayPut)
    }

    func testLowBatteryOutsideStaysPutOnlyAtAdvancedLevel() {
        let middle = engine(.middle).evaluate(context(250) { $0.batteryFraction = 0.1 })
        XCTAssertEqual(middle.level, .urgent)
        XCTAssertFalse(middle.stayPut)
        let advanced = engine(.advanced).evaluate(context(80) { $0.batteryFraction = 0.1 })
        XCTAssertTrue(advanced.stayPut)
    }

    func testLateEveningAndAwayAddsLateTrigger() {
        let d = engine(.middle).evaluate(context(250, hour: 19))
        XCTAssertTrue(d.triggers.contains(.lateAndAway))
    }

    func testLateTriggerNotUsedAtMidday() {
        let d = engine(.middle).evaluate(context(250, hour: 12))
        XCTAssertFalse(d.triggers.contains(.lateAndAway))
    }

    func testMovingAwayDetectedFromPreviousDistance() {
        let d = engine(.middle).evaluate(context(280) { $0.previousDistanceFromHome = 250 })
        XCTAssertTrue(d.triggers.contains(.movingAway))
    }

    func testNoResponseEscalates() {
        let d = engine(.middle).evaluate(context(250) { $0.unansweredPromptSeconds = 100 })
        XCTAssertEqual(d.level, .guide)
        XCTAssertTrue(d.triggers.contains(.noResponse))
    }

    func testWeakSignalOutsideHomeMeansStayPut() {
        let d = engine(.middle).evaluate(context(250) { $0.horizontalAccuracy = 300 })
        XCTAssertTrue(d.stayPut)
    }

    func testTriggerPriorityListCoversEveryTrigger() {
        XCTAssertEqual(Set(Trigger.priority), Set(Trigger.allCases))
        XCTAssertEqual(Trigger.priority.count, Trigger.allCases.count)
    }
}
