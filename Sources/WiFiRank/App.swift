import AppKit
import CoreLocation
import CoreWLAN
import RankCore
import SwiftUI

@MainActor
@Observable final class PanelModel {
    enum Phase: Equatable {
        case permission, denied, scanning, ready, problem(ScanFailure)
    }
    var phase: Phase = .permission
    var points: [AccessPoint] = []
    var selected: Set<String> = []
    var connection: Connection?
    var editing = false
    var comparison = Comparison(points: [], selected: [], connection: nil)

    func compare() {
        comparison = Comparison(points: points, selected: selected, connection: connection)
    }
}

@main @MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, CLLocationManagerDelegate, CWEventDelegate {
    private let location = CLLocationManager()
    private let wireless = Wireless()
    private let client = CWWiFiClient.shared()
    private let panel = PanelModel()
    private let popover = NSPopover()
    private let selectedKey = "selectedNetworkNames"
    private lazy var item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var scanTask: Task<Void, Never>?
    private var linkTask: Task<Void, Never>?
    private var isOpen = false

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        panel.selected = Set(UserDefaults.standard.stringArray(forKey: selectedKey) ?? [])
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "wifi", accessibilityDescription: "Wi-Fi Rank")
            button.imagePosition = .imageLeading
            button.target = self
            button.action = #selector(toggle)
            button.toolTip = "Wi-Fi Rank"
        }
        popover.behavior = .transient
        popover.delegate = self
        location.delegate = self
        client.delegate = self
        for event in [CWEventType.ssidDidChange, .bssidDidChange, .powerDidChange] {
            try? client.startMonitoringEvent(with: event)
        }
        updateLink()
    }

    // Link events update the menu title without starting a network scan.
    nonisolated func ssidDidChangeForWiFiInterface(withName interfaceName: String) {
        Task { @MainActor in updateLink() }
    }

    nonisolated func bssidDidChangeForWiFiInterface(withName interfaceName: String) {
        Task { @MainActor in updateLink() }
    }

    nonisolated func powerStateDidChangeForWiFiInterface(withName interfaceName: String) {
        Task { @MainActor in updateLink() }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            updateLink()
            if isOpen { checkAccess() }
        }
    }

    private var authorized: Bool {
        switch location.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse: return true
        default: return false
        }
    }

    private func updateLink() {
        linkTask?.cancel()
        guard authorized else {
            showLink(nil)
            return
        }
        linkTask = Task {
            let connection = await wireless.connection()
            guard !Task.isCancelled else { return }
            showLink(connection)
        }
    }

    private func showLink(_ connection: Connection?) {
        guard panel.connection != connection else { return }
        panel.connection = connection
        let name = connection?.ssid
        item.button?.title = name.map { " " + $0.prefix(18) + ($0.count > 18 ? "…" : "") } ?? ""
        item.button?.toolTip = name ?? "Wi-Fi Rank"
        if isOpen && panel.phase == .ready { panel.compare() }
    }

    @objc private func toggle() {
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        guard let button = item.button else { return }
        isOpen = true
        checkAccess()
        let view = MenuPanel(model: panel, access: { [weak self] in self?.requestAccess() },
                             save: { [weak self] names in self?.save(names) })
        let controller = NSHostingController(rootView: view)
        controller.sizingOptions = [.preferredContentSize]
        popover.contentViewController = controller
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    func popoverDidClose(_ notification: Notification) {
        isOpen = false
        clearScan()
        popover.contentViewController = nil
    }

    private func clearScan() {
        scanTask?.cancel()
        scanTask = nil
        panel.points = []
        panel.editing = false
        panel.compare()
    }

    private func requestAccess() {
        if location.authorizationStatus == .notDetermined {
            location.requestWhenInUseAuthorization()
        } else if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices") {
            NSWorkspace.shared.open(url)
        }
    }

    private func checkAccess() {
        guard authorized else {
            clearScan()
            showLink(nil)
            panel.phase = location.authorizationStatus == .notDetermined ? .permission : .denied
            return
        }
        guard isOpen, scanTask == nil else { return }
        panel.phase = .scanning
        scanTask = Task {
            do {
                let result = try await wireless.scan()
                guard !Task.isCancelled, isOpen, authorized else { return }
                showLink(result.connection)
                panel.points = result.points
                panel.compare()
                panel.editing = panel.selected.isEmpty && !result.points.isEmpty
                panel.phase = .ready
            } catch {
                guard !Task.isCancelled, isOpen else { return }
                panel.phase = .problem((error as? ScanFailure) ?? .failed)
                updateLink()
            }
        }
    }

    private func save(_ names: Set<String>) {
        panel.selected = names
        UserDefaults.standard.set(names.sorted(), forKey: selectedKey)
        panel.compare()
        panel.editing = false
    }
}
