import Foundation

/// Banked limit resets (and, for Antigravity, AI credits) for one subscription.
///
/// Fetched only while the panel is open: the menu bar icon never shows them.
public struct ResetCreditInventory: Identifiable, Equatable, Sendable {
    /// Seat ID this inventory belongs to.
    public let id: String
    public let vendor: VendorKind
    /// Expiry of each available reset, soonest first; `nil` means the reset never expires.
    public let resets: [TimeInterval?]
    /// Antigravity AI credit balance. Antigravity has no limit resets, only these credits.
    public let aiCredits: Double?

    public init(id: String, vendor: VendorKind, resets: [TimeInterval?] = [], aiCredits: Double? = nil) {
        self.id = id
        self.vendor = vendor
        self.resets = ResetCreditParsers.sortedExpirations(resets)
        self.aiCredits = aiCredits
    }

    /// Resets still usable at `now`.
    public func availableResets(at now: TimeInterval) -> [TimeInterval?] {
        resets.filter { expiry in expiry.map { $0 > now } ?? true }
    }
}

/// The limit-reset line in a seat's panel row.
public enum ResetCreditLine: Equatable, Sendable {
    case loading
    case loaded(ResetCreditInventory)
}

public enum ResetCreditParsers {
    /// Upper bound on resets per subscription; anything larger is treated as malformed.
    static let maximumResets = 50

    /// Parses `rateLimitResetCredits` from a Codex app-server `account/rateLimits/read` reply line.
    ///
    /// Returns `nil` when the reply has no reset-credit block (older Codex builds), and an empty list
    /// when the account has none.
    public static func parseCodexAppServerReply(_ line: String, now: TimeInterval) -> [TimeInterval?]? {
        guard let data = line.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let result = obj["result"] as? [String: Any],
              let block = result["rateLimitResetCredits"] as? [String: Any] else {
            return nil
        }
        var resets: [TimeInterval?] = []
        if let credits = block["credits"] as? [[String: Any]] {
            for credit in credits where (credit["status"] as? String) == "available" {
                let expiry = epochSeconds(credit["expiresAt"])
                if let expiry, expiry <= now { continue }
                resets.append(expiry)
            }
        } else if let count = block["availableCount"] as? Int, count > 0 {
            // Details were left out: only the count is known.
            resets = Array(repeating: nil, count: count)
        }
        guard resets.count <= maximumResets else { return nil }
        return sortedExpirations(resets)
    }

    /// Parses the `cedar_ember` block of Claude's `GET /api/oauth/usage?cedar_ember=1` response.
    ///
    /// Only unpaused grants that have started and not expired count; a grant with `resets_left: 2`
    /// contributes two resets. Returns `nil` when the block is missing or the account isn't eligible.
    public static func parseClaudeUsageResponse(_ data: Data, now: TimeInterval) -> [TimeInterval?]? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let block = root["cedar_ember"] as? [String: Any],
              block["eligible"] as? Bool == true,
              let grants = block["grants"] as? [[String: Any]] else {
            return nil
        }
        var resets: [TimeInterval?] = []
        for grant in grants {
            guard grant["paused"] as? Bool == false,
                  let left = grant["resets_left"] as? Int, left > 0 else { continue }
            if let raw = grant["starts_at"] as? String {
                guard let start = isoTimestamp(raw), start <= now else { continue }
            }
            var expiry: TimeInterval?
            if let raw = grant["ends_at"] as? String {
                guard let end = isoTimestamp(raw), end > now else { continue }
                expiry = end
            }
            guard left <= maximumResets - resets.count else { return nil }
            resets.append(contentsOf: repeatElement(expiry, count: left))
        }
        return sortedExpirations(resets)
    }

    /// Parses `agy -p /credits` output, e.g. `Remaining credits\t120`.
    public static func parseAgyCredits(_ text: String) -> Double? {
        for line in text.split(whereSeparator: \.isNewline) {
            let fields = line.split(separator: "\t").map { $0.trimmingCharacters(in: .whitespaces) }
            guard fields.count >= 2, fields[0].lowercased() == "remaining credits" else { continue }
            return Double(fields[1].replacingOccurrences(of: ",", with: ""))
        }
        return nil
    }

    /// Soonest expiry first; resets that never expire go last.
    static func sortedExpirations(_ resets: [TimeInterval?]) -> [TimeInterval?] {
        resets.sorted { lhs, rhs in
            switch (lhs, rhs) {
            case let (l?, r?): l < r
            case (.some, nil): true
            default: false
            }
        }
    }

    private static func epochSeconds(_ any: Any?) -> TimeInterval? {
        guard let n = (any as? NSNumber)?.doubleValue, n > 0 else { return nil }
        // Tolerate millisecond timestamps.
        return n > 100_000_000_000 ? n / 1000 : n
    }

    private static func isoTimestamp(_ raw: String) -> TimeInterval? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: raw) { return date.timeIntervalSince1970 }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: raw)?.timeIntervalSince1970
    }
}
