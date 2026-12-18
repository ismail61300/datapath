import AppKit
import CoreLocation
import CoreWLAN
import Network
import Observation

/// Current network facts: expensive path (phone hotspot), Wi-Fi name, Location permission (macOS hides the SSID without it).
@MainActor @Observable
final class NetworkWatcher: NSObject, CLLocationManagerDelegate {
    private(set) var isExpensive = false
    private(set) var ssid: String?
    private(set) var locationAuthorized = false

    @ObservationIgnored private let monitor = NWPathMonitor()
    @ObservationIgnored private let location = CLLocationManager()

    func start() {
        location.delegate = self
        refresh()
        monitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in
                self?.isExpensive = path.isExpensive
                self?.refresh()
            }
        }
        monitor.start(queue: .global(qos: .utility))
    }

    /// First time: the system prompt. After a denial the prompt never returns, so open the Privacy pane.
    func requestLocation() {
        if location.authorizationStatus == .notDetermined {
            location.requestWhenInUseAuthorization()
        } else {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_LocationServices")!)
        }
    }

    /// Also called by a timer: the Wi-Fi name can change without a path update.
    func refresh() {
        let status = location.authorizationStatus
        locationAuthorized = status == .authorizedAlways || status == .authorized
        ssid = locationAuthorized ? CWWiFiClient.shared().interface()?.ssid() : nil
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.refresh() }
    }
}
