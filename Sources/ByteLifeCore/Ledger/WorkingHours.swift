import Foundation

/// The local hours of one ledger day, with each activity measured in its original unit.
public struct WorkingHours: Sendable {
    public enum Lane: CaseIterable, Sendable {
        case keystrokes, tokens, attention

        var kinds: [MetricKind] {
            switch self {
            case .keystrokes: return DayStory.kinds(for: .labor)
            case .tokens: return DayStory.kinds(for: .token)
            case .attention: return DayStory.kinds(for: .hours)
            }
        }
    }

    public struct Hour: Identifiable, Sendable {
        public let start: Date
        public let label: String
        public let values: [Lane: Int64]
        public var id: Date { start }
    }

    public let hours: [Hour]

    /// Returns every hour tied for a positive peak, in chronological order.
    public func peakHours(for lane: Lane) -> [Hour] {
        guard let peak = hours.compactMap({ $0.values[lane] }).max(), peak > 0 else { return [] }
        return hours.filter { $0.values[lane] == peak }
    }

    init(dayEpoch: Int64, minutes: [Int: [MetricKind: Int64]], calendar: Calendar) {
        let start = Date(timeIntervalSince1970: TimeInterval(dayEpoch))
        let nextMidnight = calendar.dateInterval(of: .day, for: start)?.end
        // A ledger created in a different time zone may start partway through the viewer's local day.
        let minuteCount: Int
        if calendar.startOfDay(for: start) == start, let nextMidnight {
            minuteCount = Int(nextMidnight.timeIntervalSince(start) / 60)
        } else {
            // Without the original time zone, preserve a recorded tail on a long day. Damaged
            // minute indices must never expand the timeline beyond a plausible accounting day.
            let lastMinute = minutes.keys.filter { (0..<(26 * 60)).contains($0) }.max() ?? -1
            minuteCount = max(24 * 60, lastMinute + 1)
        }
        var slots: [Hour] = []
        var minute = 0
        while minute < minuteCount {
            let date = start.addingTimeInterval(TimeInterval(minute * 60))
            let clock = calendar.dateComponents([.hour, .minute], from: date)
            let clockMinute = clock.minute ?? 0
            let boundary = min(minuteCount, minute + 60 - clockMinute)
            var values: [Lane: Int64] = [:]
            for position in minute..<boundary {
                guard let readings = minutes[position] else { continue }
                for lane in Lane.allCases {
                    for kind in lane.kinds {
                        if let value = readings[kind] { values[lane, default: 0] += value }
                    }
                }
            }
            let label = String(format: "%02d:%02d", clock.hour ?? 0, clockMinute)
            slots.append(Hour(start: date, label: label, values: values))
            minute = boundary
        }

        let clocks = Dictionary(grouping: slots, by: \.label)
        hours = slots.map { slot in
            guard (clocks[slot.label]?.count ?? 0) > 1 else { return slot }
            let offset = calendar.timeZone.secondsFromGMT(for: slot.start) / 60
            let zone = String(format: "UTC%@%02d:%02d", offset < 0 ? "−" : "+", abs(offset) / 60, abs(offset) % 60)
            return Hour(start: slot.start, label: "\(slot.label) \(zone)", values: slot.values)
        }
    }
}
