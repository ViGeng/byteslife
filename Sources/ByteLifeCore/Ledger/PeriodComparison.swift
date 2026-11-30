import Foundation

/// Two adjacent calendar periods share a row only on days when both sides recorded the metric.
public struct PeriodComparison {
    public struct Row: Identifiable {
        public let metric: LedgerHistoryMetric
        public let selectedDays: Int
        public let previousDays: Int
        public let matchedDays: Int
        public let selectedTotal: Int64?
        public let previousTotal: Int64?
        public var id: String { metric.id }

        public var change: Int64? {
            guard let selectedTotal, let previousTotal else { return nil }
            return selectedTotal - previousTotal
        }
    }

    public let granularity: PeriodGranularity
    public let selectedRange: ClosedRange<Date>?
    public let previousRange: ClosedRange<Date>?
    public let dayCount: Int
    public let isInProgress: Bool
    public let excludesExtraMonthDays: Bool
    public let rows: [Row]

    public init?(
        granularity: PeriodGranularity,
        anchorDay: Int64,
        totalsByDay: [Int64: [MetricKind: Int64]],
        now: Date = Date(),
        calendar: Calendar = .current
    ) {
        guard granularity.isAggregate else { return nil }
        let periodCalendar = granularity == .week ? PeriodGrouping.isoCalendar(calendar) : calendar
        let unit: Calendar.Component = granularity == .week ? .weekOfYear : .month
        let anchor = Date(timeIntervalSince1970: TimeInterval(anchorDay))
        let today = periodCalendar.startOfDay(for: now)
        guard let selected = periodCalendar.dateInterval(of: unit, for: anchor),
            selected.start <= today,
            let previousStart = periodCalendar.dateInterval(of: unit, for: selected.start.addingTimeInterval(-1))?.start
        else { return nil }

        let eligibleEnd = min(today, selected.end)
        let selectedDays = periodCalendar.dateComponents([.day], from: selected.start, to: eligibleEnd).day ?? 0
        let previousDays = periodCalendar.dateComponents([.day], from: previousStart, to: selected.start).day ?? 0
        let dayCount = min(selectedDays, previousDays)
        let dates = (0..<dayCount).compactMap { offset -> (selected: Date, previous: Date)? in
            guard let selectedDay = periodCalendar.date(byAdding: .day, value: offset, to: selected.start),
                let previousDay = periodCalendar.date(byAdding: .day, value: offset, to: previousStart)
            else { return nil }
            return (periodCalendar.startOfDay(for: selectedDay), periodCalendar.startOfDay(for: previousDay))
        }

        self.granularity = granularity
        self.dayCount = dates.count
        self.isInProgress = today < selected.end
        self.excludesExtraMonthDays =
            granularity == .month
            && (selectedDays > previousDays || (eligibleEnd == selected.end && selectedDays < previousDays))
        self.selectedRange = dates.last.map { selected.start...$0.selected }
        self.previousRange = dates.last.map { previousStart...$0.previous }

        // A stored midnight from another time zone can share a local date with another rollup.
        let eligibleEpochs = Int64(previousStart.timeIntervalSince1970)..<Int64(eligibleEnd.timeIntervalSince1970)
        var totalsByLocalDate: [Date: [MetricKind: Int64]] = [:]
        for (epoch, totals) in totalsByDay where eligibleEpochs.contains(epoch) {
            let localDate = periodCalendar.startOfDay(for: Date(timeIntervalSince1970: TimeInterval(epoch)))
            totalsByLocalDate[localDate, default: [:]].merge(totals, uniquingKeysWith: +)
        }
        let pairs = dates.map {
            (selected: totalsByLocalDate[$0.selected] ?? [:], previous: totalsByLocalDate[$0.previous] ?? [:])
        }
        let modules: [LedgerModule] = [.traffic, .storage, .cognition, .mechanics, .exposure]
        self.rows = modules.map { module in
            let metric = module.metrics[0]
            let readings = pairs.map { (metric.value(in: $0.selected), metric.value(in: $0.previous)) }
            var matchedDays = 0
            var selectedTotal: Int64 = 0
            var previousTotal: Int64 = 0
            for case (let selected?, let previous?) in readings {
                matchedDays += 1
                selectedTotal += selected
                previousTotal += previous
            }
            return Row(
                metric: metric,
                selectedDays: readings.filter { $0.0 != nil }.count,
                previousDays: readings.filter { $0.1 != nil }.count,
                matchedDays: matchedDays,
                selectedTotal: matchedDays > 0 ? selectedTotal : nil,
                previousTotal: matchedDays > 0 ? previousTotal : nil)
        }
    }
}
