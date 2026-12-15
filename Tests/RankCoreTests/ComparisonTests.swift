import RankCore
import Testing

struct ComparisonTests {
    private let current = Connection(ssid: "Demo", bssid: "a")
    private func point(_ name: String, id: String, channel: Int, rssi: Int) -> AccessPoint {
        AccessPoint(ssid: name, bssid: id, band: .ghz5, channel: channel, width: 20, rssi: rssi, noise: -95)
    }

    @Test func comparesActualRadioAndDoesNotSuggestTheSameSSID() {
        let a = point("Demo", id: "A", channel: 36, rssi: -78)
        let b = point("Demo", id: "B", channel: 40, rssi: -42)
        let c = point("Test", id: "C", channel: 44, rssi: -60)
        let all = Comparison(points: [a,b,c], selected: ["Demo", "Test"], connection: current)
        #expect(all.networks.first?.best.point == b)
        #expect(all.current?.point == a)
        #expect(all.suggestion?.ssid == "Test")
        let only = Comparison(points: [a,b,c], selected: ["Demo"], connection: current)
        #expect(only.suggestion == nil)
    }

    @Test func unselectedOrUnknownConnectionHasNoInventedScore() {
        let points = [point("Demo", id: "A", channel: 36, rssi: -80),
                      point("Test", id: "B", channel: 40, rssi: -45)]
        for link in [nil, Connection(ssid: "Demo", bssid: nil), Connection(ssid: "Demo", bssid: "X")] {
            let result = Comparison(points: points, selected: ["Demo", "Test"], connection: link)
            #expect(result.current == nil)
            #expect(result.suggestion == nil)
        }
        let result = Comparison(points: points, selected: ["Test"], connection: current)
        #expect(result.current == nil)
        #expect(result.suggestion == nil)
    }

    @Test func recommendsOnlyFromTenPoints() {
        var differences = Set<Int>()
        for target in [-45, -46] {
            let other = point("Test", id: "B", channel: 40, rssi: target)
            for rssi in -85 ... target {
                let a = point("Demo", id: "A", channel: 36, rssi: rssi)
                let result = Comparison(points: [a, other], selected: ["Demo", "Test"], connection: current)
                let difference = result.networks[0].best.score - result.networks[1].best.score
                differences.insert(difference)
                #expect((result.suggestion != nil) == (difference >= 10))
            }
        }
        #expect(differences.contains(9))
        #expect(differences.contains(10))
    }

    @Test func qualityBoundaries() {
        #expect([0, 39, 40, 54, 55, 69, 70, 84, 85, 100].map { Quality(score: $0) } ==
                [.weak, .weak, .poor, .poor, .fair, .fair, .good, .good, .excellent, .excellent])
    }
}
