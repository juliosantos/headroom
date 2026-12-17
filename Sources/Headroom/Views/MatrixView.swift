import HeadroomCore
import SwiftUI

struct MatrixView: View {
    @ObservedObject var model: HeadroomModel

    private static let col5hWidth: CGFloat = 66
    private static let col7dWidth: CGFloat = 68
    private static let colScoreWidth: CGFloat = 62

    var body: some View {
        if model.snapshot.seats.isEmpty && !model.hasSpeedData {
            VStack(spacing: 0) {
                columnHeader
                emptyState
            }
        } else {
            ScrollView {
                VStack(spacing: 0) {
                    if !model.snapshot.seats.isEmpty {
                        columnHeader
                        VStack(spacing: 0) {
                            ForEach(Array(model.vendorGroups.enumerated()), id: \.element.vendor) { index, group in
                                if index > 0 {
                                    Rectangle()
                                        .fill(Color.primary.opacity(0.07))
                                        .frame(height: 1)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 4)
                                }
                                VStack(spacing: Metrics.rowSpacing) {
                                    ForEach(group.seats) { seat in
                                        SeatRowView(
                                            seat: seat,
                                            resetLine: model.resetCreditLine(for: seat),
                                            now: model.now,
                                            displayMode: model.preferences.displayMode,
                                            isFocused: model.focusedSeatID == seat.id,
                                            col5hWidth: Self.col5hWidth,
                                            col7dWidth: Self.col7dWidth,
                                            colScoreWidth: Self.colScoreWidth
                                        ) {
                                            model.copySeatCommand(seat)
                                        }
                                    }
                                }
                            }
                        }
                        .padding(.vertical, Metrics.bodyVerticalPadding)
                    }

                    SpeedSectionView(model: model)
                }
            }
        }
    }

    private var columnHeader: some View {
        let modeSuffix = model.preferences.displayMode.shortLabel
        return HStack(spacing: 0) {
            Text("SUBSCRIPTION")
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("5-HOUR")
                .frame(width: Self.col5hWidth, alignment: .leading)
                .help("5-hour window (% \(modeSuffix))")
            Text("7-DAY")
                .frame(width: Self.col7dWidth, alignment: .leading)
                .help("7-day window (% \(modeSuffix))")
            Text("HEADROOM")
                .frame(width: Self.colScoreWidth, alignment: .trailing)
                .help("Projected 7-day % unused at reset at \(Int(model.config.dailyPacePct.rounded()))%/day (★ includes preference/weight)")
        }
        .font(.system(size: 9.5, weight: .semibold))
        .foregroundStyle(HeadroomPalette.caption)
        .padding(.horizontal, 16)
        .frame(height: Metrics.columnHeaderHeight)
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Image(systemName: "gauge.with.dots.needle.0percent")
                .font(.system(size: 22))
                .foregroundStyle(HeadroomPalette.caption)
            Text("No Claude, Codex, or Antigravity caches found")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(HeadroomPalette.caption)
            Text("Press ⌘R to query installed CLIs live, or run a session once.")
                .font(.system(size: 11))
                .foregroundStyle(HeadroomPalette.caption)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(20)
    }
}

private struct SeatRowView: View {
    let seat: ScoredSeat
    let resetLine: ResetCreditLine?
    let now: TimeInterval
    let displayMode: UsageDisplayMode
    let isFocused: Bool
    let col5hWidth: CGFloat
    let col7dWidth: CGFloat
    let colScoreWidth: CGFloat
    let activate: () -> Void
    @State private var hovering = false

    private var subtitleText: String {
        var parts = [seat.reading.subtitle]
        if !seat.inlineNote.isEmpty {
            parts.append(seat.inlineNote)
        }
        if let extra = seat.reading.formattedExtraLabel(for: displayMode) {
            parts.append(extra)
        }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        Button(action: activate) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(seat.reading.name)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Text(subtitleText)
                            .font(.system(size: 9.5))
                            .foregroundStyle(HeadroomPalette.caption)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.trailing, 6)

                    windowCell(seat.reading.window5h, isShort: true, reserved: false)
                        .frame(width: col5hWidth, alignment: .leading)

                    windowCell(seat.reading.window7d, isShort: false, reserved: seat.score.isReserved)
                        .frame(width: col7dWidth, alignment: .leading)

                    ScorePill(score: seat.score, isBest: seat.isBest)
                        .frame(width: colScoreWidth, alignment: .trailing)
                }
                .frame(height: Metrics.rowHeight)
                switch resetLine {
                case let .loaded(inventory):
                    ResetCreditLineView(inventory: inventory, now: now)
                case .loading:
                    ResetCreditLoadingView()
                case nil:
                    EmptyView()
                }
            }
            .padding(.horizontal, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(SeatRowButtonStyle(isFocused: isFocused, hovering: hovering))
        .hidesFocusEffect()
        .onHover { hovering = $0 }
        .padding(.horizontal, 8)
        .help(tooltipText)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(seat.reading.name)
        .accessibilityValue(accessibilitySummary)
    }

    @ViewBuilder
    private func windowCell(_ window: QuotaWindow?, isShort: Bool, reserved: Bool) -> some View {
        if let window {
            // A 5-hour window that hasn't started has nothing used and no reset time until first use.
            let idle = isShort && !window.isActiveShortWindow
            let shown = displayMode.displayPercent(fromUsed: window.used)
            HStack(spacing: 6) {
                RingGaugeView(
                    usedPercent: window.used,
                    diameter: 14,
                    lineWidth: 2.2,
                    reserved: reserved,
                    displayMode: displayMode
                )
                VStack(alignment: .leading, spacing: 0.5) {
                    Text("\(Int(shown.rounded()))%")
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.primary)
                    Text(idle ? "not started" : UsageFormatting.countdown(until: window.resetsAt, now: now))
                        .font(.system(size: 9).monospacedDigit())
                        .foregroundStyle(HeadroomPalette.caption)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        } else {
            Text("—")
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(HeadroomPalette.caption)
                .padding(.leading, 4)
        }
    }

    private var tooltipText: String {
        var parts: [String] = []
        if !seat.detailNote.isEmpty { parts.append(seat.detailNote) }
        parts.append("Click to copy: \(seat.reading.command)")
        return parts.joined(separator: " · ")
    }

    private var accessibilitySummary: String {
        var parts: [String] = []
        let label = displayMode.shortLabel
        if let w5 = seat.reading.window5h {
            let idle = !w5.isActiveShortWindow
            let pct = Int(displayMode.displayPercent(fromUsed: w5.used).rounded())
            parts.append("5-hour \(pct) percent \(label)\(idle ? ", not started" : "")")
        }
        if let w7 = seat.reading.window7d {
            let pct = Int(displayMode.displayPercent(fromUsed: w7.used).rounded())
            parts.append("7-day \(pct) percent \(label)")
        }
        parts.append("score \(seat.score.badgeText)")
        if case let .loaded(resetCredits) = resetLine {
            if let credits = resetCredits.aiCredits {
                parts.append("\(Int(credits)) AI credits")
            } else {
                parts.append("\(resetCredits.availableResets(at: now).count) limit resets")
            }
        }
        return parts.joined(separator: ", ")
    }
}

private struct ScorePill: View {
    let score: HeadroomScore
    let isBest: Bool

    private var text: String {
        isBest ? "★ \(score.badgeText)" : score.badgeText
    }

    private var colors: (fg: Color, bg: Color) {
        if isBest {
            return (HeadroomPalette.green, Color(red: 0.23, green: 0.82, blue: 0.52).opacity(0.18))
        }
        switch score {
        case let .available(_, raw):
            if raw >= 1 {
                return (HeadroomPalette.blue, Color(red: 0.28, green: 0.62, blue: 1.0).opacity(0.15))
            } else if raw <= -1 {
                return (HeadroomPalette.red, Color(red: 1.0, green: 0.38, blue: 0.35).opacity(0.15))
            }
            return (HeadroomPalette.caption, Color.primary.opacity(0.08))
        case .throttled:
            if score.isReserved {
                return (HeadroomPalette.amber, Color(red: 1.0, green: 0.66, blue: 0.22).opacity(0.15))
            }
            return (HeadroomPalette.red, Color(red: 1.0, green: 0.35, blue: 0.37).opacity(0.16))
        case .deferred, .unknown:
            return (HeadroomPalette.caption, Color.primary.opacity(0.07))
        }
    }

    var body: some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
            .foregroundStyle(colors.fg)
            .padding(.horizontal, 6)
            .frame(height: 17)
            .background(Capsule().fill(colors.bg))
            .fixedSize()
    }
}

/// The best seat isn't highlighted here; its ★ pill in the headroom column marks it.
private struct SeatRowButtonStyle: ButtonStyle {
    let isFocused: Bool
    let hovering: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: 6).fill(.quaternary).opacity(hovering ? 1 : 0)
                    RoundedRectangle(cornerRadius: 6).fill(.tertiary).opacity(configuration.isPressed ? 1 : 0)
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(Color.accentColor, lineWidth: 1.8)
                    .opacity(isFocused ? 1 : 0)
            }
    }
}
