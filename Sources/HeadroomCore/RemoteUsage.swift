import Foundation

/// Reads the `usage.json` another Mac's Headroom exports, for machines without signed-in CLIs.
struct RemoteUsageSource: Sendable {
    typealias Fetch = @Sendable (URLRequest) async -> Data?

    /// Folder URL the export is served from, e.g. `https://mac-mini.example.ts.net`.
    let baseURL: URL
    /// Last good export, shown with its real age while the other Mac is unreachable.
    let cacheURL: URL
    var fetch: Fetch = Self.httpFetch

    /// - Parameter forceLive: ask the other Mac for a live check first. Static hosts and rate-limited or
    ///   timed-out requests fall back to its latest export.
    func document(forceLive: Bool) async -> ExportDocument? {
        if forceLive {
            // The server waits up to 22 seconds for the providers.
            var request = Self.request(baseURL.appendingPathComponent("refresh"), timeout: 30)
            request.httpMethod = "POST"
            request.setValue("1", forHTTPHeaderField: "X-Headroom-Refresh")
            if let document = await load(request) { return document }
        }
        if let document = await load(Self.request(baseURL.appendingPathComponent(SnapshotExporter.fileName), timeout: 10)) {
            return document
        }
        return (try? Data(contentsOf: cacheURL)).flatMap(Self.decode)
    }

    private func load(_ request: URLRequest) async -> ExportDocument? {
        guard let data = await fetch(request), let document = Self.decode(data) else { return nil }
        try? FileManager.default.createDirectory(
            at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try? data.write(to: cacheURL, options: .atomic)
        return document
    }

    static func decode(_ data: Data) -> ExportDocument? {
        guard let document = try? JSONDecoder().decode(ExportDocument.self, from: data), document.version == 1 else {
            return nil
        }
        return document
    }

    private static func request(_ url: URL, timeout: TimeInterval) -> URLRequest {
        URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
    }

    private static let httpFetch: Fetch = { request in
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else {
            return nil
        }
        return data
    }
}

extension ExportDocument {
    /// Rebuilds seat readings as of `now`. Windows that reset since the export roll forward, and ages include
    /// the time since it was written.
    func readings(now: TimeInterval) -> [SeatReading] {
        seats.compactMap { seat in
            guard let vendor = VendorKind(rawValue: seat.vendor) else { return nil }
            return SeatReading(
                id: seat.id,
                vendor: vendor,
                name: seat.name,
                subtitle: seat.subtitle,
                windows: [seat.session, seat.weekly].compactMap { $0?.window(now: now) },
                extraLabel: seat.extraLabel,
                extraQuota: seat.extra.map { ModelQuotaLabel(name: $0.name, used: $0.used) },
                ageSeconds: seat.ageSeconds.map { $0 + max(0, now - generatedAt) },
                note: seat.note,
                limitReached: seat.limitReached,
                command: vendor == .antigravity ? "agy" : vendor.rawValue,
                // The export has no pool flag; Antigravity's second pool is always named `<profile>-claude`.
                isAuxiliaryPool: vendor == .antigravity && seat.id.hasSuffix("-claude")
            )
        }
    }

    var resetCreditInventories: [ResetCreditInventory] {
        resetCredits.compactMap { row in
            VendorKind(rawValue: row.vendor).map {
                ResetCreditInventory(id: row.id, vendor: $0, resets: row.resets, aiCredits: row.aiCredits)
            }
        }
    }
}

private extension ExportWindow {
    func window(now: TimeInterval) -> QuotaWindow {
        var window = QuotaWindow.normalized(used: used, lengthHours: lengthHours, resetsAt: resetsAt, now: now)
        window.rolled = window.rolled || rolled
        return window
    }
}
