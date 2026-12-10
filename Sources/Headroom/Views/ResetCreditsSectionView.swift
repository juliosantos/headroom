import HeadroomCore
import SwiftUI

/// Banked limit resets per subscription. Only part of the panel; never drawn in the menu bar.
struct ResetCreditsSectionView: View {
    let model: HeadroomModel

    var body: some View {
        let rows = model.resetCreditRows
        if !rows.isEmpty {
            VStack(spacing: 0) {
                Rectangle()
                    .fill(.separator)
                    .frame(height: Metrics.separatorHeight)
                    .padding(.top, 2)

                HStack(spacing: 6) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(HeadroomPalette.green)
                    Text("LIMIT RESETS")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(HeadroomPalette.caption)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .frame(height: Metrics.resetSectionHeaderHeight)

                VStack(spacing: 0) {
                    ForEach(rows, id: \.seat.id) { row in
                        ResetCreditRowView(name: row.seat.reading.name, inventory: row.inventory, now: model.now)
                    }
                }
                .padding(.bottom, Metrics.bodyVerticalPadding)
            }
        }
    }
}

private struct ResetCreditRowView: View {
    let name: String
    let inventory: ResetCreditInventory
    let now: TimeInterval

    private static let urgentSeconds: TimeInterval = 24 * 3600

    private var resets: [TimeInterval?] { inventory.availableResets(at: now) }

    private var countText: String {
        if let credits = inventory.aiCredits {
            return "\(credits.formatted(.number.precision(.fractionLength(0...1)))) AI credits"
        }
        switch resets.count {
        case 0: return "None"
        case 1: return "1 reset"
        default: return "\(resets.count) resets"
        }
    }

    private var expiryText: String? {
        guard inventory.aiCredits == nil, !resets.isEmpty else { return nil }
        let shown = resets.prefix(3).map { expiry in
            expiry.map { UsageFormatting.countdown(until: $0, now: now) } ?? "never"
        }
        var text = (resets.count == 1 ? "expires in " : "expire in ") + shown.joined(separator: ", ")
        if resets.count > 3 { text += " +\(resets.count - 3)" }
        return text
    }

    private var isUrgent: Bool {
        guard let soonest = resets.first, let soonest else { return false }
        return soonest - now < Self.urgentSeconds
    }

    private var tooltip: String {
        if inventory.aiCredits != nil {
            return "Antigravity has no limit resets; AI credits cover usage past the quota."
        }
        guard !resets.isEmpty else { return "No banked limit resets." }
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        let lines = resets.map { expiry in
            expiry.map { "Expires " + formatter.string(from: Date(timeIntervalSince1970: $0)) } ?? "No expiry"
        }
        return lines.joined(separator: "\n")
    }

    var body: some View {
        HStack(spacing: 6) {
            Text(name)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
            Spacer(minLength: 6)
            Text(countText)
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(resets.isEmpty && (inventory.aiCredits ?? 0) == 0 ? HeadroomPalette.caption : .primary)
            if let expiryText {
                Text(expiryText)
                    .font(.system(size: 9.5).monospacedDigit())
                    .foregroundStyle(isUrgent ? HeadroomPalette.amber : HeadroomPalette.caption)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 16)
        .frame(height: Metrics.resetRowHeight)
        .contentShape(Rectangle())
        .help(tooltip)
        .accessibilityElement(children: .combine)
    }
}
