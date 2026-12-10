import HeadroomCore
import SwiftUI

/// Banked limit resets for one seat, drawn inside its row under the name. Only part of the panel; never drawn
/// in the menu bar.
struct ResetCreditLineView: View {
    let inventory: ResetCreditInventory
    let now: TimeInterval

    private static let urgentSeconds: TimeInterval = 24 * 3600

    private var resets: [TimeInterval?] { inventory.availableResets(at: now) }

    private var isEmpty: Bool {
        inventory.aiCredits.map { $0 == 0 } ?? resets.isEmpty
    }

    private var countText: String {
        if let credits = inventory.aiCredits {
            return "\(credits.formatted(.number.precision(.fractionLength(0...1)))) AI credits"
        }
        switch resets.count {
        case 0: return "No limit resets"
        case 1: return "1 limit reset"
        default: return "\(resets.count) limit resets"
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
        return resets.map { expiry in
            expiry.map { "Expires " + formatter.string(from: Date(timeIntervalSince1970: $0)) } ?? "No expiry"
        }.joined(separator: "\n")
    }

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "arrow.counterclockwise")
                .font(.system(size: 8.5, weight: .bold))
                .foregroundStyle(isEmpty ? HeadroomPalette.caption : HeadroomPalette.green)
            Text(countText)
                .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(isEmpty ? HeadroomPalette.caption : .primary)
            if let expiryText {
                Text("· " + expiryText)
                    .font(.system(size: 10).monospacedDigit())
                    .foregroundStyle(isUrgent ? HeadroomPalette.amber : HeadroomPalette.caption)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .frame(height: Metrics.resetLineHeight - 4)
        .padding(.bottom, 4)
        .contentShape(Rectangle())
        .help(tooltip)
        .accessibilityElement(children: .combine)
    }
}

/// Placeholder in a seat's row while its limit resets are first fetched.
struct ResetCreditLoadingView: View {
    var body: some View {
        HStack(spacing: 5) {
            ProgressView()
                .controlSize(.mini)
                .scaleEffect(0.7)
                .frame(width: 9, height: 9)
            Text("Checking limit resets…")
                .font(.system(size: 10))
                .foregroundStyle(HeadroomPalette.caption)
            Spacer(minLength: 0)
        }
        .frame(height: Metrics.resetLineHeight - 4)
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Checking limit resets")
    }
}
