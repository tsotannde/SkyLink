import Foundation

/// Written only by the tunnel extension; the app reads one consistent snapshot.
struct TrafficUsage: Codable {
    static let storageKey = "trafficUsage.v1"
    static let suiteName = "group.com.adebayosotannde.SkyLink"
    var downloaded: UInt64 = 0
    var uploaded: UInt64 = 0
    var sessionID: String = ""
    var lastRX: UInt64 = 0
    var lastTX: UInt64 = 0
    var downloadSpeed: Double = 0
    var uploadSpeed: Double = 0
    var updatedAt: Date = .distantPast

    static func load(from defaults: UserDefaults?) -> TrafficUsage {
        guard let data = defaults?.data(forKey: storageKey),
              let usage = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return usage
    }

    func save(to defaults: UserDefaults?) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults?.set(data, forKey: Self.storageKey)
        defaults?.synchronize()
    }
}

struct TrafficUsageAccumulator {
    var usage: TrafficUsage
    private var previousUptime: TimeInterval?

    init(usage: TrafficUsage = TrafficUsage()) { self.usage = usage }

    mutating func record(rx: UInt64, tx: UInt64, sessionID: String,
                         uptime: TimeInterval, date: Date = Date()) {
        let sameSession = usage.sessionID == sessionID
        // WireGuard counters start over when the adapter or peer restarts.
        let rxDelta = sameSession && rx >= usage.lastRX ? rx - usage.lastRX : rx
        let txDelta = sameSession && tx >= usage.lastTX ? tx - usage.lastTX : tx
        let interval = previousUptime.map { uptime - $0 } ?? 0
        usage.downloaded = adding(rxDelta, to: usage.downloaded)
        usage.uploaded = adding(txDelta, to: usage.uploaded)
        usage.downloadSpeed = sameSession && interval > 0 && rx >= usage.lastRX ? Double(rxDelta) / interval : 0
        usage.uploadSpeed = sameSession && interval > 0 && tx >= usage.lastTX ? Double(txDelta) / interval : 0
        usage.lastRX = rx
        usage.lastTX = tx
        usage.sessionID = sessionID
        usage.updatedAt = date
        previousUptime = uptime
    }

    mutating func stop() {
        usage.downloadSpeed = 0
        usage.uploadSpeed = 0
        previousUptime = nil
    }

    private func adding(_ bytes: UInt64, to total: UInt64) -> UInt64 {
        let result = total.addingReportingOverflow(bytes)
        return result.overflow ? UInt64.max : result.partialValue
    }

    /// A missing/malformed report is not a zero-counter report.
    static func counters(in configuration: String) -> (rx: UInt64, tx: UInt64)? {
        var rx: UInt64 = 0, tx: UInt64 = 0
        var hasRX = false, hasTX = false
        for line in configuration.split(separator: "\n") {
            let pair = line.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard pair.count == 2 else { continue }
            let key = pair[0].trimmingCharacters(in: .whitespaces)
            guard ["rx_bytes", "transfer_rx", "tx_bytes", "transfer_tx"].contains(key) else { continue }
            guard let value = UInt64(pair[1].trimmingCharacters(in: .whitespaces)) else { return nil }
            if key == "rx_bytes" || key == "transfer_rx" {
                let sum = rx.addingReportingOverflow(value)
                guard !sum.overflow else { return nil }
                rx = sum.partialValue; hasRX = true
            } else {
                let sum = tx.addingReportingOverflow(value)
                guard !sum.overflow else { return nil }
                tx = sum.partialValue; hasTX = true
            }
        }
        return hasRX && hasTX ? (rx, tx) : nil
    }
}
