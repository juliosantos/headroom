import Foundation

/// JSON snapshot of the scored seats, written on every refresh when `exportDirectory` is configured.
/// The phone dashboard (`web/index.html`) polls this file.
public enum SnapshotExporter {
    public static let fileName = "usage.json"

    public static func document(_ snapshot: HeadroomSnapshot, config: HeadroomConfig) -> ExportDocument {
        ExportDocument(
            generatedAt: snapshot.collectedAt,
            host: ProcessInfo.processInfo.hostName.components(separatedBy: ".").first ?? "",
            dailyPacePct: config.dailyPacePct,
            seats: snapshot.seats.map(ExportSeat.init)
        )
    }

    public static func encode(_ snapshot: HeadroomSnapshot, config: HeadroomConfig) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(document(snapshot, config: config))
    }

    /// Best effort: export failures never affect the app.
    public static func write(_ snapshot: HeadroomSnapshot, config: HeadroomConfig, toDirectory path: String) {
        let dir = URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
        let fm = FileManager.default
        do {
            let data = try encode(snapshot, config: config)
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
}

public struct ExportWindow: Encodable, Sendable {
    public let used: Double
    public let lengthHours: Double
    public let resetsAt: TimeInterval?
    public let rolled: Bool
    /// False for an idle 5-hour window (shown as "—" in the panel).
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
