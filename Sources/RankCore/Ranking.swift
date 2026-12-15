public enum Band: String, Sendable {
    case ghz2, ghz5, ghz6, unknown
}

public struct AccessPoint: Hashable, Sendable {
    public let ssid: String
    public let bssid: String?
    public let band: Band
    public let channel: Int
    public let width: Int
    public let rssi: Int
    public let noise: Int?

    public init(ssid: String, bssid: String?, band: Band, channel: Int, width: Int, rssi: Int, noise: Int?) {
        self.ssid = ssid
        self.bssid = bssid
        self.band = band
        self.channel = channel
        self.width = width
        self.rssi = rssi
        self.noise = noise.flatMap { (-126 ... -1).contains($0) ? $0 : nil }
    }

    // Estimate the occupied range in MHz. A scan does not report airtime usage.
    fileprivate var spectrum: Range<Int>? {
        guard (1...233).contains(channel) else { return nil }
        let first: Int
        switch band {
        case .unknown:
            return nil
        case .ghz2:
            guard channel <= 14 else { return nil }
            let center = channel == 14 ? 2484 : 2407 + 5 * channel
            // For 40 MHz, the extension channel can be above or below the primary.
            let halfWidth = width == 40 ? 20 : 10
            return (center - halfWidth)..<(center + halfWidth)
        case .ghz5:
            switch channel {
            case 36...64: first = 36
            case 100...144: first = 100
            case 149...177: first = 149
            default: return nil
            }
        case .ghz6:
            if channel == 2 { return 5925..<5945 }
            first = 1
        }
        // Different primary channels can belong to the same bonded block.
        let size = [40, 80, 160, 320].contains(width) ? width : 20
        let base = band == .ghz5 ? 5000 : 5950
        let start = base + 5 * first - 10 + (5 * (channel - first) / size) * size
        return start..<(start + size)
    }
}

public struct RatedPoint: Sendable {
    public let point: AccessPoint
    public let score: Int
    public let overlaps: Int
    public var hasChannelEstimate: Bool { point.spectrum != nil }
    public var snr: Int? { point.noise.map { point.rssi - $0 } }

    fileprivate init(_ point: AccessPoint, overlaps: Int?) {
        self.point = point
        self.overlaps = overlaps ?? 0
        // These ranges are ranking heuristics. Missing inputs get half credit.
        func scale(_ value: Int, _ low: Int, _ high: Int) -> Double {
            Double(min(max(value, low), high) - low) / Double(high - low)
        }
        let signal = scale(point.rssi, -85, -45)
        let quiet = point.noise.map { scale(-$0, 70, 100) } ?? 0.5
        let margin = point.noise.map { scale(point.rssi - $0, 5, 40) } ?? 0.5
        let clear = overlaps.map { 2 / (2 + Double($0)) } ?? 0.5
        score = Int((35 * signal + 15 * quiet + 30 * margin + 20 * clear).rounded())
    }

    fileprivate static func preferred(_ a: Self, _ b: Self) -> Bool {
        if a.score != b.score { return a.score > b.score }
        let left = a.point, right = b.point
        if left.rssi != right.rssi { return left.rssi > right.rssi }
        if left.ssid != right.ssid { return left.ssid < right.ssid }
        return (left.bssid ?? "", left.band.rawValue, left.channel, left.width, left.noise ?? 0)
            < (right.bssid ?? "", right.band.rawValue, right.channel, right.width, right.noise ?? 0)
    }
}

public struct NetworkRank: Sendable {
    public let ssid: String
    public let points: [RatedPoint]
    // Dictionary(grouping:) creates nonempty groups in their input order.
    public var best: RatedPoint { points[0] }
}

public enum Ranking {
    public static func rank(_ points: [AccessPoint], selected: Set<String>) -> [NetworkRank] {
        let eligible = Array(Set(points.filter {
            selected.contains($0.ssid) && !$0.ssid.isEmpty && (-126 ... -1).contains($0.rssi)
        }))
        let spans = eligible.map(\.spectrum)
        let rated = eligible.indices.map { index in
            let count = spans[index].map { span in
                spans.indices.filter { other in
                    other != index && spans[other]?.overlaps(span) == true
                }.count
            }
            return RatedPoint(eligible[index], overlaps: count)
        }
        return Dictionary(grouping: rated, by: { $0.point.ssid })
            .map { NetworkRank(ssid: $0.key, points: $0.value.sorted(by: RatedPoint.preferred)) }
            .sorted { RatedPoint.preferred($0.best, $1.best) }
    }
}
