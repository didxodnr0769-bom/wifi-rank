import CoreWLAN
import RankCore

enum ScanFailure: Error {
    case unavailable, poweredOff, unreadable, failed
}

struct Scan {
    let points: [AccessPoint]
    let connection: Connection?
}

private extension CWChannel {
    var band: Band {
        switch channelBand {
        case .band2GHz: return .ghz2
        case .band5GHz: return .ghz5
        case .band6GHz: return .ghz6
        default: return .unknown
        }
    }

    var widthMHz: Int {
        switch channelWidth {
        case .width20MHz: return 20
        case .width40MHz: return 40
        case .width80MHz: return 80
        case .width160MHz: return 160
        default: return 0
        }
    }
}

private extension CWInterface {
    var connection: Connection? {
        guard powerOn(), let name = ssid(), !name.isEmpty else { return nil }
        return Connection(ssid: name, bssid: bssid())
    }
}

// CoreWLAN scans block until completion. Serialize them off the main actor.
actor Wireless {
    func connection() -> Connection? {
        CWWiFiClient.shared().interface()?.connection
    }

    func scan() throws -> Scan {
        try Task.checkCancellation()
        guard let device = CWWiFiClient.shared().interface() else { throw ScanFailure.unavailable }
        guard device.powerOn() else { throw ScanFailure.poweredOff }
        let radios = try device.scanForNetworks(withSSID: nil)
        try Task.checkCancellation()
        var points = radios.compactMap { radio -> AccessPoint? in
            guard let ssid = radio.ssid, !ssid.isEmpty else { return nil }
            let channel = radio.wlanChannel
            return AccessPoint(ssid: ssid, bssid: radio.bssid, band: channel?.band ?? .unknown,
                               channel: channel?.channelNumber ?? 0, width: channel?.widthMHz ?? 0,
                               rssi: radio.rssiValue, noise: radio.noiseMeasurement)
        }
        let current = device.connection
        // Some scans omit the associated AP. Use its live reading when identifiable.
        if let current, current.bssid != nil, !points.contains(where: current.matches),
           let channel = device.wlanChannel() {
            points.append(AccessPoint(ssid: current.ssid, bssid: current.bssid, band: channel.band,
                                      channel: channel.channelNumber, width: channel.widthMHz,
                                      rssi: device.rssiValue(), noise: device.noiseMeasurement()))
        }
        if !radios.isEmpty && points.isEmpty { throw ScanFailure.unreadable }
        return Scan(points: points, connection: current)
    }
}
