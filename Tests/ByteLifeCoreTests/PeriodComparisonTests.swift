import XCTest

@testable import ByteLifeCore

final class PeriodComparisonTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    private func epoch(_ year: Int, _ month: Int, _ day: Int) -> Int64 {
        DayBucket.dayEpoch(for: date(year, month, day), calendar: calendar)
    }

    func testOpenISOWeekExcludesTodayAndComparesAcrossYears() throws {
        let comparison = try XCTUnwrap(
            PeriodComparison(
                granularity: .week, anchorDay: epoch(2026, 1, 1),
                totalsByDay: [
                    epoch(2025, 12, 22): [.networkBytesIn: 5, .networkBytesOut: 2],
                    epoch(2025, 12, 29): [.networkBytesOut: 9],
                    epoch(2025, 12, 25): [.networkBytesIn: 100],
                    epoch(2026, 1, 1): [.networkBytesIn: 1_000],
                ],
                now: date(2026, 1, 1).addingTimeInterval(12 * 3600), calendar: calendar
            ))
        XCTAssertEqual(comparison.selectedRange, date(2025, 12, 29)...date(2025, 12, 31))
        XCTAssertEqual(comparison.previousRange, date(2025, 12, 22)...date(2025, 12, 24))
        XCTAssertEqual(comparison.dayCount, 3)
        XCTAssertTrue(comparison.isInProgress)
        let row = try XCTUnwrap(comparison.rows.first { $0.metric == LedgerModule.traffic.metrics[0] })
        XCTAssertEqual(row.matchedDays, 1)
        XCTAssertEqual(row.selectedTotal, 9)
        XCTAssertEqual(row.previousTotal, 7)
        XCTAssertEqual(row.change, 2)
    }

    func testOnlyMatchedDatesContributeAndExplicitZeroRemainsAReading() throws {
        let comparison = try XCTUnwrap(
            PeriodComparison(
                granularity: .week, anchorDay: epoch(2026, 3, 29),
                totalsByDay: [
                    epoch(2026, 3, 16): [.inputKeystrokes: 100],
                    epoch(2026, 3, 17): [.inputKeystrokes: 0, .aiOutputTokens: 1],
                    epoch(2026, 3, 22): [.inputKeystrokes: 8],
                    epoch(2026, 3, 24): [.inputKeystrokes: 3],
                    epoch(2026, 3, 25): [.inputKeystrokes: 17, .aiInputTokens: 100],
                    epoch(2026, 3, 29): [.inputKeystrokes: 0],
                ],
                now: date(2026, 3, 30), calendar: calendar
            ))
        XCTAssertEqual(comparison.dayCount, 7)
        XCTAssertFalse(comparison.isInProgress)
        let keys = try XCTUnwrap(comparison.rows.first { $0.metric == LedgerModule.mechanics.metrics[0] })
        XCTAssertEqual(keys.selectedDays, 3)
        XCTAssertEqual(keys.previousDays, 3)
        XCTAssertEqual(keys.matchedDays, 2)
        XCTAssertEqual(keys.selectedTotal, 3)
        XCTAssertEqual(keys.previousTotal, 8)
        XCTAssertEqual(keys.change, -5)
        let tokens = try XCTUnwrap(comparison.rows.first { $0.metric == LedgerModule.cognition.metrics[0] })
        XCTAssertEqual(tokens.selectedDays, 1)
        XCTAssertEqual(tokens.previousDays, 1)
        XCTAssertEqual(tokens.matchedDays, 0)
        XCTAssertNil(tokens.selectedTotal)
        XCTAssertNil(tokens.previousTotal)
        XCTAssertNil(tokens.change)
    }

    func testForeignMidnightsFollowSidebarGroupingAndMergeOnTheSameLocalDate() throws {
        var tokyo = calendar
        tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        let priorTokyo = tokyo.date(from: DateComponents(year: 2026, month: 11, day: 23))!
        let selectedTokyo = tokyo.date(from: DateComponents(year: 2026, month: 11, day: 30))!
        let berlinSunday = epoch(2026, 11, 29)
        let totals: [Int64: [MetricKind: Int64]] = [
            DayBucket.dayEpoch(for: priorTokyo, calendar: tokyo): [.networkBytesIn: 4],
            DayBucket.dayEpoch(for: selectedTokyo, calendar: tokyo): [.networkBytesIn: 8],
            berlinSunday: [.networkBytesIn: 2, .networkBytesOut: 1],
        ]
        let groups = PeriodGrouping.groups(
            daysWithData: Array(totals.keys), granularity: .week,
            totalsByDay: totals, calendar: calendar)
        XCTAssertEqual(groups.map(\.dayCount), [2, 1])
        let comparison = try XCTUnwrap(
            PeriodComparison(
                granularity: .week, anchorDay: try XCTUnwrap(groups.first?.id), totalsByDay: totals,
                now: date(2026, 12, 1), calendar: calendar
            ))
        let row = try XCTUnwrap(comparison.rows.first { $0.metric == LedgerModule.traffic.metrics[0] })
        XCTAssertEqual(row.selectedDays, 1)
        XCTAssertEqual(row.previousDays, 1)
        XCTAssertEqual(row.matchedDays, 1)
        XCTAssertEqual(row.selectedTotal, 11)
        XCTAssertEqual(row.previousTotal, 4)
        XCTAssertEqual(row.change, 7)
    }

    func testHistoricalMonthsCompareCalendarDayNumbersThroughLeapDay() throws {
        let comparison = try XCTUnwrap(
            PeriodComparison(
                granularity: .month, anchorDay: epoch(2024, 3, 10),
                totalsByDay: [
                    epoch(2024, 2, 29): [.aiInputTokens: 0],
                    epoch(2024, 3, 29): [.aiInputTokens: 6, .aiOutputTokens: 4, .aiCacheReadTokens: 100],
                    epoch(2024, 3, 30): [.aiInputTokens: 300],
                ],
                now: date(2024, 4, 1), calendar: calendar
            ))
        XCTAssertEqual(comparison.dayCount, 29)
        XCTAssertEqual(comparison.selectedRange, date(2024, 3, 1)...date(2024, 3, 29))
        XCTAssertEqual(comparison.previousRange, date(2024, 2, 1)...date(2024, 2, 29))
        XCTAssertTrue(comparison.excludesExtraMonthDays)
        let row = try XCTUnwrap(comparison.rows.first { $0.metric == LedgerModule.cognition.metrics[0] })
        XCTAssertEqual(row.selectedTotal, 10)
        XCTAssertEqual(row.previousTotal, 0)
        XCTAssertEqual(row.change, 10)
    }

    func testFirstDayHasNoComparisonYetAndFutureAndDaySelectionsAreIneligible() throws {
        let anchor = epoch(2026, 6, 1)
        let now = date(2026, 6, 1)
        for granularity in [PeriodGranularity.week, .month] {
            let comparison = try XCTUnwrap(
                PeriodComparison(
                    granularity: granularity, anchorDay: anchor, totalsByDay: [:], now: now, calendar: calendar
                ))
            XCTAssertEqual(comparison.dayCount, 0)
            XCTAssertNil(comparison.selectedRange)
            XCTAssertNil(comparison.previousRange)
            XCTAssertTrue(comparison.rows.allSatisfy { $0.selectedTotal == nil && $0.previousTotal == nil })
        }
        XCTAssertNil(
            PeriodComparison(
                granularity: .day, anchorDay: anchor, totalsByDay: [:],
                now: now, calendar: calendar))
        XCTAssertNil(
            PeriodComparison(
                granularity: .month, anchorDay: epoch(2026, 7, 1),
                totalsByDay: [:], now: now, calendar: calendar))
    }
}
