import ByteLifeCore
import SwiftUI

struct WorkingHoursView: View {
    let hours: WorkingHours
    @State private var selectedStart: Date?
    @Environment(\.colorScheme) private var scheme

    private var selected: WorkingHours.Hour? {
        hours.hours.first { $0.start == selectedStart } ?? hours.hours.first { !$0.values.isEmpty }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Working hours")
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if let selected {
                    Picker("Inspect hour", selection: Binding(get: { selected.start }, set: { selectedStart = $0 })) {
                        ForEach(hours.hours) { hour in Text(hour.label).tag(hour.start) }
                    }
                    .fixedSize()
                }
            }

            if let selected {
                ForEach(WorkingHours.Lane.allCases, id: \.self) { lane in
                    laneView(lane, selected: selected)
                }
            } else {
                Text("No typing, AI usage, or attentive time was recorded for this day.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func laneView(_ lane: WorkingHours.Lane, selected: WorkingHours.Hour) -> some View {
        let peaks = hours.peakHours(for: lane)
        let peakValue = peaks.first?.values[lane] ?? 0
        let peakLabel: String
        if let first = peaks.first {
            let tied = peaks.count > 1 ? " (\(peaks.count) hours tied)" : ""
            peakLabel = "Peak of \(amount(peakValue, lane)) at \(first.label)\(tied)"
        } else {
            peakLabel = hours.hours.contains { $0.values[lane] != nil } ? "No activity recorded" : "No readings"
        }

        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(title(lane)).font(.callout.weight(.medium))
                Text(peakLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .help(peaks.map(\.label).joined(separator: ", "))
                Spacer()
                Text(selected.values[lane].map { amount($0, lane) } ?? "No reading")
                    .font(.callout).monospacedDigit()
                    .accessibilityLabel("\(title(lane)) at \(selected.label)")
                    .accessibilityValue(selected.values[lane].map { amount($0, lane) } ?? "No reading")
            }
            HStack(spacing: 2) {
                ForEach(hours.hours) { hour in
                    let value = hour.values[lane]
                    Button {
                        selectedStart = hour.start
                    } label: {
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(hour.id == selected.id ? Color.primary.opacity(0.12) : .secondary.opacity(0.055))
                            if let value {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(color(lane))
                                    .frame(height: max(2, 25 * CGFloat(value) / CGFloat(max(1, peakValue))))
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 26)
                        .overlay {
                            if hour.id == selected.id {
                                RoundedRectangle(cornerRadius: 2)
                                    .strokeBorder(Color.primary.opacity(0.65), lineWidth: 1)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focusable(false)
                    .help("\(hour.label) · \(value.map { amount($0, lane) } ?? "No reading")")
                }
            }
            // The hour picker exposes all three readings without a tab stop for every bar.
            .accessibilityHidden(true)
            if lane == .attention {
                HStack(spacing: 2) {
                    ForEach(hours.hours) { hour in
                        let short = String(hour.label.prefix(2))
                        Text(["00", "06", "12", "18"].contains(short) ? short : "")
                            .font(.caption2.monospacedDigit())
                            .frame(maxWidth: .infinity)
                    }
                }
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            }
        }
    }

    private func title(_ lane: WorkingHours.Lane) -> String {
        switch lane {
        case .keystrokes: return "Keystrokes"
        case .tokens: return "AI tokens"
        case .attention: return "Attentive time"
        }
    }

    private func amount(_ value: Int64, _ lane: WorkingHours.Lane) -> String {
        switch lane {
        case .keystrokes: return "\(ByteFormatting.grouped(value)) \(value == 1 ? "keystroke" : "keystrokes")"
        case .tokens: return "\(ByteFormatting.grouped(value)) \(value == 1 ? "token" : "tokens")"
        case .attention:
            return value < 60 ? "\(value)s" : "\(value / 60)m \(value % 60)s"
        }
    }

    private func color(_ lane: WorkingHours.Lane) -> Color {
        switch lane {
        case .keystrokes: return LatticePalette.coral(scheme)
        case .tokens: return LatticePalette.amber(scheme)
        case .attention: return LatticePalette.green(scheme)
        }
    }
}
