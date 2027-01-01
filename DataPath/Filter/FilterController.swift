import Foundation
@preconcurrency import NetworkExtension
import Observation
import SystemExtensions

@MainActor @Observable final class FilterController: NSObject {
    static let shared = FilterController()
    static let extensionID = "com.datapath.DataPath.Filter"

    enum Status: Equatable { case notInstalled, waitingForApproval, needsReboot, disabled, active, failed(String) }
    private(set) var status: Status = .notInstalled

    private var desiredBlocked: Set<String> = []
    private var desiredWatched: Set<String> = []
    private var desiredBlockAll = false
    private var desiredWatchAll = false
    /// Install-flow state the system cannot tell us (approval / reboot / error); cleared once the filter is enabled.
    private var pending: Status?
    private var observer: NSObjectProtocol?

    private override init() {
        super.init()
        observer = NotificationCenter.default.addObserver(forName: .NEFilterConfigurationDidChange, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        refresh()
    }

    /// Re-reads NEFilterManager; status is derived from `isEnabled` and the saved configuration only.
    private func refresh() {
        let m = NEFilterManager.shared()
        m.loadFromPreferences { [weak self] error in
            Task { @MainActor in
                guard let self else { return }
                if let error { self.status = .failed(error.localizedDescription); return }
                if m.providerConfiguration == nil { self.status = self.pending ?? .notInstalled; return }
                if m.isEnabled { self.pending = nil; self.status = .active } else { self.status = self.pending ?? .disabled }
                self.pushDesired(m)
            }
        }
    }

    func install() {
        let req = OSSystemExtensionRequest.activationRequest(forExtensionWithIdentifier: Self.extensionID, queue: .main)
        req.delegate = self
        OSSystemExtensionManager.shared.submitRequest(req)
    }

    /// Launch: re-submit the activation request when a filter configuration exists, so a newer embedded extension replaces the installed one.
    /// Same version completes silently; never installs for a user who did not.
    func reactivateIfInstalled() {
        let m = NEFilterManager.shared()
        m.loadFromPreferences { [weak self] error in
            Task { @MainActor in
                if error == nil, m.providerConfiguration != nil, m.isEnabled { self?.install() }
            }
        }
    }

    /// `blocked`: bundle IDs to drop. `watched`: apps with a rule; their open flows are tracked, so a later block cuts them.
    /// `blockAll`: drop every non-local flow. `watchAll`: track every flow, so any later block also cuts open ones.
    func apply(blocked: Set<String>, watched: Set<String>, blockAll: Bool = false, watchAll: Bool = false) {
        guard blocked != desiredBlocked || watched != desiredWatched || blockAll != desiredBlockAll || watchAll != desiredWatchAll else { return }
        desiredBlocked = blocked
        desiredWatched = watched
        desiredBlockAll = blockAll
        desiredWatchAll = watchAll
        let m = NEFilterManager.shared()
        guard m.providerConfiguration != nil else { return } // applied once installed
        pushDesired(m)
    }

    /// Writes the sets only when they differ from the saved ones, so saveToPreferences is skipped otherwise.
    private func pushDesired(_ m: NEFilterManager) {
        guard let cfg = m.providerConfiguration else { return }
        let config = vendorConfiguration()
        let saved = cfg.vendorConfiguration
        if (saved?["blocked"] as? [String]) == config["blocked"] as? [String] && (saved?["watched"] as? [String]) == config["watched"] as? [String]
            && (saved?["blockAll"] as? Bool ?? false) == desiredBlockAll && (saved?["watchAll"] as? Bool ?? false) == desiredWatchAll { return }
        cfg.vendorConfiguration = config
        m.providerConfiguration = cfg
        m.saveToPreferences { [weak self] error in
            Task { @MainActor in if let error { self?.status = .failed(error.localizedDescription) } }
        }
    }

    private func vendorConfiguration() -> [String: Any] {
        ["blocked": desiredBlocked.sorted(), "watched": desiredWatched.sorted(), "blockAll": desiredBlockAll, "watchAll": desiredWatchAll]
    }

    private func configureManager() {
        let m = NEFilterManager.shared()
        m.loadFromPreferences { [weak self] error in
            Task { @MainActor in
                guard let self else { return }
                if let error { self.status = .failed(error.localizedDescription); return }
                let cfg = m.providerConfiguration ?? NEFilterProviderConfiguration()
                cfg.filterSockets = true
                cfg.filterPackets = false
                cfg.vendorConfiguration = self.vendorConfiguration()
                m.providerConfiguration = cfg
                m.localizedDescription = "DataPath"
                m.isEnabled = true
                m.saveToPreferences { error in
                    Task { @MainActor in
                        if let error { self.status = .failed(error.localizedDescription); return }
                        self.refresh() // the user may not have approved yet: read isEnabled back
                    }
                }
            }
        }
    }
}

extension FilterController: OSSystemExtensionRequestDelegate {
    nonisolated func request(_ request: OSSystemExtensionRequest, actionForReplacingExtension existing: OSSystemExtensionProperties,
                             withExtension ext: OSSystemExtensionProperties) -> OSSystemExtensionRequest.ReplacementAction { .replace }

    nonisolated func requestNeedsUserApproval(_ request: OSSystemExtensionRequest) {
        Task { @MainActor in self.pending = .waitingForApproval; self.status = .waitingForApproval }
    }

    nonisolated func request(_ request: OSSystemExtensionRequest, didFinishWithResult result: OSSystemExtensionRequest.Result) {
        Task { @MainActor in
            if result == .willCompleteAfterReboot { self.pending = .needsReboot; self.status = .needsReboot; return }
            self.pending = nil
            self.configureManager()
        }
    }

    nonisolated func request(_ request: OSSystemExtensionRequest, didFailWithError error: Error) {
        let msg = error.localizedDescription
        Task { @MainActor in self.pending = nil; self.status = .failed(msg) }
    }
}
