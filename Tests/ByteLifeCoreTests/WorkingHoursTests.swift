import Foundation
import XCTest

@testable import ByteLifeCore

final class WorkingHoursTests: XCTestCase {
    private func calendar(in zone: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: zone))
        return calendar
    }

    private func epoch(_ year: Int, _ month: Int, _ day: Int, in calendar: Calendar) throws -> Int64 {
        let date = try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: month, day: day)))
        return DayBucket.dayEpoch(for: date, calendar: calendar)
    }

    func testStorePreservesMissingAndZeroValuesAndExcludesCacheMemos() throws {
        let store = try SampleStore(path: ":memory:")
        let start = Date(timeIntervalSince1970: TimeInterval(try epoch(2026, 1, 14, in: .current)))
        let morning = start.addingTimeInterval(8 * 3600)
        try store.record([
            Sample(kind: .aiInputTokens, value: 10, timestamp: morning),
            Sample(kind: .aiOutputTokens, value: 20, timestamp: morning.addingTimeInterval(600)),
            Sample(kind: .aiCacheReadTokens, value: 80, timestamp: morning),
            Sample(kind: .aiCacheCreationTokens, value: 200, timestamp: morning),
            Sample(kind: .inputKeystrokes, value: 0, timestamp: morning),
            Sample(kind: .screenAttentiveSeconds, value: 150, timestamp: morning.addingTimeInterval(3600)),
            Sample(kind: .aiOutputTokens, value: 600, timestamp: start.addingTimeInterval(-3600)),
        ])

        let summary = try store.workingHours(forDayEpoch: Int64(start.timeIntervalSince1970))
        let early = try XCTUnwrap(summary.hours.first { $0.label == "08:00" })
        let later = try XCTUnwrap(summary.hours.first { $0.label == "09:00" })
        XCTAssertEqual(early.values[.tokens], 30)
        XCTAssertEqual(early.values[.keystrokes], 0)
        XCTAssertNil(early.values[.attention])
        XCTAssertNil(later.values[.tokens])
        XCTAssertEqual(later.values[.attention], 150)
        XCTAssertEqual(summary.peakHours(for: .keystrokes).count, 0)
        XCTAssertEqual(summary.peakHours(for: .tokens).map(\.label), ["08:00"])
    }

    func testAnEmptyDayHasInspectableHoursAndNoPeaks() throws {
        let calendar = try calendar(in: "Europe/Berlin")
        let summary = WorkingHours(dayEpoch: try epoch(2026, 1, 14, in: calendar), minutes: [:], calendar: calendar)
        XCTAssertEqual(summary.hours.count, 24)
        XCTAssertTrue(summary.hours.allSatisfy { $0.values.isEmpty })
        XCTAssertTrue(WorkingHours.Lane.allCases.allSatisfy { summary.peakHours(for: $0).isEmpty })
    }

    func testInvalidMinuteCannotExpandTheTimelineAfterTravel() throws {
        let berlin = try calendar(in: "Europe/Berlin")
        let newYork = try calendar(in: "America/New_York")
        let start = try epoch(2026, 10, 25, in: berlin)
        let summary = WorkingHours(
            dayEpoch: start,
            minutes: [
                1499: [.inputKeystrokes: 5], Int(Int32.max): [.inputKeystrokes: 100],
            ], calendar: newYork)
        XCTAssertEqual(summary.hours.count, 25)
        XCTAssertEqual(summary.peakHours(for: .keystrokes).first?.values[.keystrokes], 5)
    }

    func testSpringTransitionSkipsTheMissingLocalHour() throws {
        let calendar = try calendar(in: "Europe/Berlin")
        let start = try epoch(2026, 3, 29, in: calendar)
        let summary = WorkingHours(dayEpoch: start, minutes: [120: [.aiInputTokens: 15]], calendar: calendar)
        XCTAssertEqual(summary.hours.count, 23)
        XCTAssertFalse(summary.hours.contains { $0.label == "02:00" })
        XCTAssertEqual(summary.peakHours(for: .tokens).map(\.label), ["03:00"])
    }

    func testFallTransitionSeparatesRepeatedHoursAndKeepsTheFinalHour() throws {
        let calendar = try calendar(in: "Europe/Berlin")
        let start = try epoch(2026, 10, 25, in: calendar)
        let summary = WorkingHours(
            dayEpoch: start,
            minutes: [
                120: [.inputKeystrokes: 7], 180: [.inputKeystrokes: 7],
                1499: [.screenAttentiveSeconds: 59],
            ], calendar: calendar)
        XCTAssertEqual(summary.hours.count, 25)
        XCTAssertEqual(summary.peakHours(for: .keystrokes).map(\.label), ["02:00 UTC+02:00", "02:00 UTC+01:00"])
        XCTAssertEqual(summary.hours.last?.label, "23:00")
        XCTAssertEqual(summary.hours.last?.values[.attention], 59)
    }

    func testHalfHourClockChangeReturnsToTheHourBoundary() throws {
        let calendar = try calendar(in: "Australia/Lord_Howe")
        let start = try epoch(2026, 10, 4, in: calendar)
        let summary = WorkingHours(
            dayEpoch: start,
            minutes: [
                149: [.inputKeystrokes: 3], 150: [.inputKeystrokes: 4],
            ], calendar: calendar)
        XCTAssertEqual(summary.hours.first { $0.label == "02:30" }?.values[.keystrokes], 3)
        XCTAssertEqual(summary.hours.first { $0.label == "03:00" }?.values[.keystrokes], 4)
        XCTAssertEqual(summary.hours.last?.label, "23:00")
    }
}
