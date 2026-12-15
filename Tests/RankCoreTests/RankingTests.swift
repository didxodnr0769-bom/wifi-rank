import RankCore
import Testing

struct RankingTests {
    private func ap(
        _ name: String = "Demo", id: String? = nil, band: Band = .ghz5,
        channel: Int = 36, width: Int = 20, rssi: Int = -50, noise: Int? = -95
    ) -> AccessPoint {
        AccessPoint(ssid: name, bssid: id, band: band, channel: channel,
                    width: width, rssi: rssi, noise: noise)
    }

    @Test func selectionPrecedesScoring() throws {
        let target = ap()
        let scan = [target, target, ap("Other"), ap(""), ap("Invalid", rssi: 0)]
        #expect(Ranking.rank(scan, selected: []).isEmpty)
        let ranks = Ranking.rank(scan, selected: ["Demo", "Invalid", "", "Missing"])
        #expect(ranks.map(\.ssid) == ["Demo"])
        let only = try #require(ranks.first)
        #expect(only.points.count == 1)
        #expect(only.best.overlaps == 0)
        #expect(only.best.score == Ranking.rank([target], selected: ["Demo"]).first?.best.score)
    }

    @Test func groupsByNameAndFavorsBestScoreOverStrongestSignal() throws {
        let strong = ap(id: "strong", rssi: -42, noise: -65)
        let clear = ap(id: "clear", channel: 48, rssi: -50, noise: -95)
        let scan = [strong, ap("Other", channel: 56, rssi: -74), clear]
        let ranks = Ranking.rank(scan, selected: ["Demo", "Other"])
        #expect(ranks.map(\.ssid) == ["Demo", "Other"])
        let first = try #require(ranks.first)
        #expect(first.points.map(\.point) == [clear, strong])
        #expect(first.best.snr == 45)
    }

    @Test func tiesAreIndependentOfScanOrder() throws {
        let scan = [ap("Z"), ap("A", id: "b"), ap("A", id: "a")]
        for list in [scan, Array(scan.reversed())] {
            let ranked = Ranking.rank(list, selected: ["A", "Z"])
            #expect(ranked.map(\.ssid) == ["A", "Z"])
            let group = try #require(ranked.first)
            #expect(group.points.compactMap(\.point.bssid) == ["a", "b"])
        }
    }

    @Test func distinguishesAdjacentChannelsAndBands() {
        let scan = [1, 6, 11].map { ap(band: .ghz2, channel: $0) } + [ap(band: .ghz6, channel: 1)]
        let initial = Ranking.rank(scan, selected: ["Demo"])
        #expect(initial.first?.points.map(\.overlaps) == [0, 0, 0, 0])
        let added = scan + [ap(band: .ghz2, channel: 3)]
        let ranked = Ranking.rank(added, selected: ["Demo"])
        #expect(ranked.first?.points.map(\.overlaps).sorted() == [0, 0, 1, 1, 2])
    }

    @Test func countsBondedBlockOnlyOncePerSelectedNeighbor() throws {
        let wide = ap(channel: 36, width: 80)
        let scan = [wide, ap("Inside", channel: 48), ap("Outside", channel: 52)]
        let all = Ranking.rank(scan, selected: ["Demo", "Inside", "Outside"])
        let overlapping = try #require(all.first { $0.ssid == "Demo" }?.best)
        let isolated = try #require(Ranking.rank(scan, selected: ["Demo"]).first?.best)
        #expect(overlapping.overlaps == 1)
        #expect(isolated.score > overlapping.score)
    }

    @Test func handlesMissingOrInvalidSamples() throws {
        let samples = [ap(rssi: Int.min), ap(rssi: Int.max), ap(rssi: -127)]
        #expect(Ranking.rank(samples, selected: ["Demo"]).isEmpty)
        for noise in [nil, 0, Int.min, Int.max] as [Int?] {
            let sample = ap(band: .unknown, channel: 0, rssi: -65, noise: noise)
            let point = try #require(Ranking.rank([sample], selected: ["Demo"]).first?.best)
            #expect(point.point.noise == nil)
            #expect(point.snr == nil)
            #expect(point.score == 50)
        }
    }

    @Test func scoreIncreasesWithBetterSignalAndLessNoise() throws {
        func score(_ point: AccessPoint) throws -> Int {
            try #require(Ranking.rank([point], selected: ["Demo"]).first?.best.score)
        }
        let best = try score(ap(rssi: -35, noise: -102))
        let typical = try score(ap(rssi: -60))
        let weak = try score(ap(rssi: -70))
        let noisy = try score(ap(rssi: -60, noise: -75))
        #expect(best == 100)
        #expect(best > typical)
        #expect(typical > weak)
        #expect(typical > noisy)
        #expect(noisy >= 0)
    }
}
