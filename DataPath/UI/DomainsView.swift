import AppKit
import SwiftUI

/// Servers each app talks to. Plain values in, so it renders offscreen with sample data.
struct DomainsRoot: View {
    let monitor: ConnectionMonitor
    var body: some View { DomainsView(monitor: monitor) }
}

struct DomainsView: View {
    var apps: [AppHosts]
    @State private var query = ""
    @State private var selected: String?

    init(monitor: ConnectionMonitor) { apps = monitor.apps }
    init(apps: [AppHosts]) { self.apps = apps }

    private var q: String { query.trimmingCharacters(in: .whitespaces).lowercased() }

    /// Apps whose name or any host matches the search.
    private var shown: [AppHosts] {
        q.isEmpty ? apps : apps.filter { nameMatches($0) || $0.hosts.contains(where: matches) }
    }

    @MainActor private func title(_ app: AppHosts) -> String { AppIdentity.display(id: app.id, name: app.name) }
    @MainActor private func nameMatches(_ app: AppHosts) -> Bool {
        title(app).lowercased().contains(q) || app.processes.contains { $0.lowercased().contains(q) }
    }

    private func matches(_ h: HostUsage) -> Bool { h.host.lowercased().contains(q) || h.ip.contains(q) }

    private var current: AppHosts? { shown.first { $0.id == selected } ?? shown.first }

    var body: some View {
        VStack(spacing: 8) {
            TextField(L(.searchPrompt), text: $query, prompt: Text(L(.searchPrompt)))
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .frame(height: Metrics.controlSize)
            if shown.isEmpty {
                Card {
                    Text(L(.domainsEmpty))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(24)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxHeight: .infinity)
            } else {
                HStack(spacing: 8) {
                    appList
                    hostList
                }
            }
        }
        .padding(Metrics.panelPadding)
        .frame(minWidth: 560, minHeight: 420)
    }

    private var appList: some View {
        Card {
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(shown) { app in
                        HStack(spacing: 8) {
                            AppIcon.view(for: app.id).frame(width: 24, height: 24)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(title(app)).font(.system(size: 13, weight: .medium)).lineLimit(1)
                                Text(([L.bytes(app.total)] + (app.processes.isEmpty ? [] : [app.processes.prefix(3).joined(separator: ", ")]))
                                        .joined(separator: " · "))
                                    .lineLimit(1).font(.system(size: 11).monospacedDigit()).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 6).padding(.vertical, 4)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(app.id == current?.id ? Color.accentColor.opacity(0.18) : .clear))
                        .contentShape(Rectangle())
                        .onTapGesture { selected = app.id }
                    }
                }
            }
            .scrollIndicators(.never)
        }
        .frame(width: 200)
        .frame(maxHeight: .infinity)
    }

    private var hostList: some View {
        let hosts = current.map { app in
            q.isEmpty || nameMatches(app) ? app.hosts : app.hosts.filter(matches)
        } ?? []
        return Card {
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(hosts) { h in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(h.host).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle)
                                Text(h.host != h.ip ? h.ip + " · :" + String(h.port) : L(.portN, h.port))
                                    .font(.system(size: 11).monospacedDigit()).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer(minLength: 8)
                            VStack(alignment: .trailing, spacing: 1) {
                                UsageText(inn: h.bytesIn, out: h.bytesOut)
                                Text(Self.ago(h.lastSeen)).font(.system(size: 11)).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, 6).padding(.vertical, 4)
                        .contextMenu { Button(L(.copy)) { Self.copy(h.host) } }
                    }
                }
            }
            .scrollIndicators(.never)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private static func copy(_ s: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(s, forType: .string)
    }

    private static func ago(_ d: Date) -> String {
        let f = RelativeDateTimeFormatter()
        f.locale = L.lang.locale
        f.unitsStyle = .short
        return f.localizedString(for: d, relativeTo: Date())
    }
}
