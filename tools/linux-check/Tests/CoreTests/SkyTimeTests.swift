import Foundation
import XCTest
@testable import Core

final class SkyTimeTests: XCTestCase {
    private let morning = Fixture.date(2026, 12, 22, 9, 0)

    func testOnlyLongBackgroundBreaksReplay() {
        var replay = ChartReplay()
        replay.resume(at: morning)
        replay.leave(at: morning)
        replay.resume(at: morning + 299)
        XCTAssertEqual(replay.cycle, 0)
        replay.leave(at: morning + 300)
        replay.leave(at: morning + 301)
        replay.resume(at: morning + 600)
        replay.resume(at: morning + 601)
        XCTAssertEqual(replay.cycle, 1)
        replay.leave(at: morning + 700)
        replay.resume(at: morning + 5000)
        XCTAssertEqual(replay.cycle, 2)
    }

    func testSkyStartsWhereItPausedAndCatchesUp() {
        let evening = morning + 9 * 3600
        XCTAssertEqual(SkyJourney(pausedAt: morning).date(at: evening), morning)
        let journey = SkyJourney(from: morning, to: evening, reduceMotion: false)
        XCTAssertEqual(journey.date(at: evening), morning)
        XCTAssertTrue((morning...evening).contains(journey.date(at: evening + journey.duration / 2)))
        XCTAssertEqual(journey.date(at: evening + 3), evening + 3)
        XCTAssertEqual(SkyJourney(from: morning, to: evening, reduceMotion: true).date(at: evening), evening)
        XCTAssertEqual(SkyJourney(from: evening, to: morning, reduceMotion: false).date(at: morning), morning)
    }

    func testOvernightAndMultipleDays() {
        let before = Fixture.date(2026, 12, 19, 23, 0)
        let after = Fixture.date(2026, 12, 22, 1, 0)
        let journey = SkyJourney(from: before, to: after, reduceMotion: false)
        XCTAssertEqual(after.timeIntervalSince(journey.previous), 7200)
        let mid = SkyMoment(date: journey.date(at: after + journey.duration / 2))
        XCTAssertTrue(mid.moon)
        XCTAssertEqual(mid.altitude, 0.55, accuracy: 0.001)
        XCTAssertEqual(mid.night, 1)
        XCTAssertEqual(SkyMoment(date: before).x, SkyMoment(date: journey.previous).x)
    }

    func testSkyLeavesRoomForHeader() {
        for minute in 0..<1440 {
            let point = SkyMoment(hour: Double(minute) / 60)
            XCTAssertGreaterThanOrEqual(point.altitude, 0.549)
            if point.altitude < 0.78 { XCTAssertGreaterThan(point.x, 0.76) }
        }
    }

    func testSkyArcAndTwilight() {
        let rising = SkyMoment(date: morning), high = SkyMoment(hour: 12), setting = SkyMoment(hour: 17)
        XCTAssertFalse(rising.moon)
        XCTAssertLessThan(rising.x, high.x)
        XCTAssertLessThan(high.x, setting.x)
        XCTAssertLessThan(high.altitude, rising.altitude)
        XCTAssertLessThan(high.altitude, setting.altitude)
        XCTAssertEqual(SkyMoment(hour: 18.75).night, 0.5, accuracy: 0.0001)
        XCTAssertEqual(SkyMoment(hour: 5.25).night, 0.5, accuracy: 0.0001)
        XCTAssertEqual(SkyMoment(hour: 5).altitude, 1.13)
        XCTAssertEqual(SkyMoment(hour: 19).altitude, 1.13)
    }
}
