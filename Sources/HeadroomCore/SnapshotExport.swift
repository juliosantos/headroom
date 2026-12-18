import Foundation

/// JSON snapshot of the scored seats, written on every refresh when `exportDirectory` is configured.
/// The phone dashboard (`web/index.html`) polls this file.
public enum SnapshotExporter {
    public static let fileName = "usage.json"

    /// - Parameters:
    ///   - resetCredits: banked limit resets per seat; only seats in `snapshot` are exported, in seat order.
    ///   - resetCreditsCheckedAt: when `resetCredits` was last fetched, or `nil` if never.
    public static func document(
        _ snapshot: HeadroomSnapshot,
        config: HeadroomConfig,
        resetCredits: [ResetCreditInventory] = [],
        resetCreditsCheckedAt: TimeInterval? = nil
    ) -> ExportDocument {
        let byID = Dictionary(resetCredits.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let seats = snapshot.seats.sorted { $0.reading.vendor.sortOrder < $1.reading.vendor.sortOrder }
        let resets = seats.compactMap { seat in
            byID[seat.id].map { ExportResetCredits($0, name: seat.reading.name, now: snapshot.collectedAt) }
        }
        return ExportDocument(
            generatedAt: snapshot.collectedAt,
            host: ProcessInfo.processInfo.hostName.components(separatedBy: ".").first ?? "",
            dailyPacePct: config.dailyPacePct,
            seats: snapshot.seats.map(ExportSeat.init),
            resetCredits: resets,
            resetCreditsCheckedAt: resetCreditsCheckedAt
        )
    }

    public static func encode(
        _ snapshot: HeadroomSnapshot,
        config: HeadroomConfig,
        resetCredits: [ResetCreditInventory] = [],
        resetCreditsCheckedAt: TimeInterval? = nil
    ) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(document(
            snapshot,
            config: config,
            resetCredits: resetCredits,
            resetCreditsCheckedAt: resetCreditsCheckedAt
        ))
    }

    /// Best effort: export failures never affect the app.
    public static func write(
        _ snapshot: HeadroomSnapshot,
        config: HeadroomConfig,
        resetCredits: [ResetCreditInventory] = [],
        resetCreditsCheckedAt: TimeInterval? = nil,
        toDirectory path: String
    ) {
        let dir = URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
        let fm = FileManager.default
        do {
            let data = try encode(
                snapshot,
                config: config,
                resetCredits: resetCredits,
                resetCreditsCheckedAt: resetCreditsCheckedAt
            )
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let target = dir.appendingPathComponent(fileName)
            let tmp = dir.appendingPathComponent(".\(fileName).\(ProcessInfo.processInfo.processIdentifier).tmp")
            try data.write(to: tmp)
            if fm.fileExists(atPath: target.path) {
                _ = try fm.replaceItemAt(target, withItemAt: tmp)
            } else {
                try fm.moveItem(at: tmp, to: target)
            }
        } catch {
            FileHandle.standardError.write(Data("headroom: export to \(dir.path) failed: \(error)\n".utf8))
        }
    }
}

public struct ExportDocument: Encodable, Sendable {
    public var version = 1
    public let generatedAt: TimeInterval
    public let host: String
    public let dailyPacePct: Double
    public let seats: [ExportSeat]
    public let resetCredits: [ExportResetCredits]
    public let resetCreditsCheckedAt: TimeInterval?
}

public struct ExportResetCredits: Encodable, Sendable {
    public let id: String
    public let vendor: String
    public let name: String
    /// Expiry (epoch seconds) of each available reset, soonest first; `null` means no expiry.
    public let resets: [TimeInterval?]
    /// Antigravity AI credit balance; Antigravity has no limit resets.
    public let aiCredits: Double?

    init(_ inventory: ResetCreditInventory, name: String, now: TimeInterval) {
        id = inventory.id
        vendor = inventory.vendor.rawValue
        self.name = name
        resets = inventory.availableResets(at: now)
        aiCredits = inventory.aiCredits
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(vendor, forKey: .vendor)
        try c.encode(name, forKey: .name)
        // Keep nulls inside the array: they mean "never expires".
        var list = c.nestedUnkeyedContainer(forKey: .resets)
        for expiry in resets {
            if let expiry { try list.encode(expiry) } else { try list.encodeNil() }
        }
        try c.encodeIfPresent(aiCredits, forKey: .aiCredits)
    }

    private enum CodingKeys: String, CodingKey {
        case id, vendor, name, resets, aiCredits
    }
}

public struct ExportWindow: Encodable, Sendable {
    public let used: Double
    public let lengthHours: Double
    public let resetsAt: TimeInterval?
    public let rolled: Bool
    /// False for a 5-hour window that hasn't started (shown as unused, "not started", in the panel).
    public let active: Bool

    init(_ w: QuotaWindow) {
        used = w.used
        lengthHours = w.lengthHours
        resetsAt = w.resetsAt
        rolled = w.rolled
        active = w.lengthHours >= 24 || w.isActiveShortWindow
    }
}

public struct ExportExtra: Encodable, Sendable {
    public let name: String
    public let used: Double
}

public struct ExportSeat: Encodable, Sendable {
    public let id: String
    public let vendor: String
    public let name: String
    public let subtitle: String
    public let isBest: Bool
    public let badge: String
    /// available | throttled | deferred | unknown
    public let state: String
    /// Projected unused % at weekly reset (the panel's headroom badge), when available.
    public let score: Double?
    public let reason: String?
    public let inlineNote: String
    public let detailNote: String
    public let note: String
    public let limitReached: String?
    public let ageSeconds: TimeInterval?
    public let session: ExportWindow?
    public let weekly: ExportWindow?
    public let extra: ExportExtra?
    public let extraLabel: String?

    init(_ seat: ScoredSeat) {
        let r = seat.reading
        id = r.id
        vendor = r.vendor.rawValue
        name = r.name
        subtitle = r.subtitle
        isBest = seat.isBest
        badge = seat.score.badgeText
        switch seat.score {
        case let .available(_, raw): state = "available"; score = raw; reason = nil
        case let .throttled(why): state = "throttled"; score = nil; reason = why
        case let .deferred(why): state = "deferred"; score = nil; reason = why
        case let .unknown(why): state = "unknown"; score = nil; reason = why
        }
        inlineNote = seat.inlineNote
        detailNote = seat.detailNote
        note = r.note
        limitReached = r.limitReached
        ageSeconds = r.ageSeconds
        session = r.window5h.map(ExportWindow.init)
        weekly = r.window7d.map(ExportWindow.init)
        extra = r.extraQuota.map { ExportExtra(name: $0.name, used: $0.used) }
        extraLabel = r.extraQuota == nil ? r.extraLabel : nil
    }
}
