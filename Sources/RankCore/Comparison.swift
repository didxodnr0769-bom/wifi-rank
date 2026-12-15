public struct Connection: Equatable, Sendable {
    public let ssid: String
    public let bssid: String?

    public init(ssid: String, bssid: String?) {
        self.ssid = ssid
        self.bssid = bssid
    }

    public func matches(_ point: AccessPoint) -> Bool {
        guard ssid == point.ssid, let bssid, !bssid.isEmpty else { return false }
        return bssid.lowercased() == point.bssid?.lowercased()
    }
}

public struct Comparison: Sendable {
    public let networks: [NetworkRank]
    public let current: RatedPoint?
    public let suggestion: NetworkRank?

    public init(points: [AccessPoint], selected: Set<String>, connection: Connection?) {
        let networks = Ranking.rank(points, selected: selected)
        self.networks = networks
        guard let connection, let network = networks.first(where: { $0.ssid == connection.ssid }) else {
            current = nil
            suggestion = nil
            return
        }
        // Never substitute the best radio's score for a different connected radio.
        let actual = network.points.first { connection.matches($0.point) }
        current = actual
        // Switching to the same SSID does not let the user select a specific radio.
        if let actual, let alternative = networks.first(where: { $0.ssid != connection.ssid }),
           alternative.best.score - actual.score >= 10 {
            suggestion = alternative
        } else {
            suggestion = nil
        }
    }
}

public enum Quality: String, Sendable {
    case excellent = "매우 좋음", good = "좋음", fair = "보통", poor = "나쁨", weak = "매우 나쁨"

    public init(score: Int) {
        switch score {
        case 85...: self = .excellent
        case 70...: self = .good
        case 55...: self = .fair
        case 40...: self = .poor
        default: self = .weak
        }
    }
}
