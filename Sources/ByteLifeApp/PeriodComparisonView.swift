import ByteLifeCore
import SwiftUI

struct PeriodComparisonView: View {
    let comparison: PeriodComparison

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(comparison.granularity == .week ? "Week comparison" : "Month comparison")
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            if let selected = comparison.selectedRange, let previous = comparison.previousRange {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
                    GridRow(alignment: .bottom) {
                        Text("Metric").frame(maxWidth: .infinity, alignment: .leading)
                        rangeHeader("Selected", selected)
                        rangeHeader("Previous", previous)
                        Text("Change").gridColumnAlignment(.trailing)
                        Text("Matched days").gridColumnAlignment(.trailing)
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    ForEach(comparison.rows) { row in
                        Divider()
                        GridRow {
                            Text(row.metric.label)
                            Text(reading(row.selectedTotal, metric: row.metric))
                            Text(reading(row.previousTotal, metric: row.metric))
                            Text(change(row)).fontWeight(.medium)
                            Text("\(row.matchedDays) of \(comparison.dayCount)")
                                .help(coverage(row))
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(row.metric.label)
                        .accessibilityValue(accessibilityValue(row))
                    }
                }
                .font(.callout)
                .monospacedDigit()
                Text(method)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Text("The comparison starts when the first day ends.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func rangeHeader(_ title: String, _ range: ClosedRange<Date>) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(title)
            Text(
                range.lowerBound == range.upperBound
                    ? range.lowerBound.formatted(.dateTime.month(.abbreviated).day().year())
                    : Date.IntervalFormatStyle().month(.abbreviated).day().year()
                        .format(range.lowerBound..<range.upperBound))
        }
        .gridColumnAlignment(.trailing)
    }

    private func reading(_ total: Int64?, metric: LedgerHistoryMetric) -> String {
        total.map(metric.formatted) ?? "—"
    }

    private func change(_ row: PeriodComparison.Row) -> String {
        guard let value = row.change else { return "—" }
        if value == 0 { return row.metric.formatted(0) }
        return (value > 0 ? "+" : "−") + row.metric.formatted(abs(value))
    }

    private func coverage(_ row: PeriodComparison.Row) -> String {
        "Readings appeared on \(row.selectedDays) of \(comparison.dayCount) selected days and \(row.previousDays) of \(comparison.dayCount) previous days. \(row.matchedDays) matched."
    }

    private func accessibilityValue(_ row: PeriodComparison.Row) -> String {
        let selected = row.selectedTotal.map(row.metric.formatted) ?? "unavailable"
        let previous = row.previousTotal.map(row.metric.formatted) ?? "unavailable"
        let difference = row.change == nil ? "unavailable" : change(row)
        return
            "The selected total is \(selected). The previous total is \(previous). The change is \(difference). \(coverage(row))"
    }

    private var method: String {
        var text =
            comparison.granularity == .week
            ? "Totals compare the same days of the week when both have readings."
            : "Totals include day numbers with readings in both months."
        if comparison.isInProgress { text += " Today is still open." }
        if comparison.excludesExtraMonthDays { text += " Extra days in the longer month are excluded." }
        return text
    }
}
