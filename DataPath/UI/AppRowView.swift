import AppKit
import SwiftUI

/// SoundPath-style app row: icon, name, today's usage, quota bar, limit menu and the allow switch.
struct AppRowView: View {
    let row: AppRow
    let model: AppModel
    /// Largest today total in the list: the share bar is relative to it.
    var maxToday: UInt64 = 0
    @State private var hovering = false

    static let limits = [100, 500, 1000, 2000, 5000, 10000]  // MB

    /// Usage first; the switch and the limit button show on hover, or always once the app has a rule.
    private var isGroup: Bool { AppIdentity.isUnowned(row.id) }
    private var hasRule: Bool { !row.rule.allowed || row.rule.quotaMB != nil }
    private var showControls: Bool { !isGroup && (hovering || hasRule) }

    private static let gap: CGFloat = 8
    /// Trailing space the controls take (gap + gauge button + gap + switch) and the total's width reserve.
    private static let controlsWidth: CGFloat = 90
    private static let totalWidth: CGFloat = 71

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 10) {
                AppIcon.view(for: row.id)
                    .frame(width: 26, height: 26)
                    .opacity(row.rule.allowed ? 1 : 0.5)
                VStack(alignment: .leading, spacing: 2) {
                    Text(AppIdentity.display(id: row.id, name: row.name))
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)
                    UsageText(inn: row.today.bytesIn, out: row.today.bytesOut)
                        .foregroundStyle(.secondary)
                    if isGroup, !row.today.children.isEmpty {
                        Text(row.today.topChildren())
                            .font(.system(size: 10)).foregroundStyle(.tertiary).lineLimit(1).truncationMode(.tail)
                    }
                }
                .padding(.trailing, showControls ? Self.controlsWidth + Self.totalWidth : Self.totalWidth)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // One trailing line centred on the name block: total, gauge, switch, 8 pt apart. The controls collapse
            // to zero width when hidden so the total sits on the row's trailing edge; the row height never changes.
            .overlay(alignment: .trailing) {
                HStack(spacing: 0) {
                    Text(L.bytes(row.today.total))
                        .font(.system(size: 13, weight: .semibold).monospacedDigit())
                        .lineLimit(1)
                    HStack(spacing: Self.gap) {
                        limitMenu
                        Toggle("", isOn: Binding(get: { row.rule.allowed }, set: { model.setAllowed($0, for: row.id) }))
                            .toggleStyle(.switch)
                            .controlSize(.small)
                            .labelsHidden()
                            .help(L(.allow))
                            .accessibilityLabel(L(.allow))
                    }
                    .padding(.leading, Self.gap)
                    .fixedSize()
                    .frame(width: showControls ? nil : 0, alignment: .trailing)
                    .clipped()
                    // Faded, not removed: VoiceOver and keyboard users still reach them.
                    .opacity(showControls ? 1 : 0)
                    .allowsHitTesting(showControls)
                }
            }
            // Bar spans from the name's leading edge to the row's trailing edge, whatever the controls do.
            Group { if let mb = row.rule.quotaMB { quotaBar(mb) } else { shareBar } }
                .padding(.leading, 36)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: row.rule.allowed ? L(.block) : L(.allow)) {
            if !isGroup { model.setAllowed(!row.rule.allowed, for: row.id) }
        }
    }

    /// Today's bytes relative to the busiest app, same bar style as the quota bar.
    private var shareBar: some View {
        let fraction = maxToday == 0 ? 0 : min(1, Double(row.today.total) / Double(maxToday))
        return Capsule().fill(Color.primary.opacity(0.1))
            .frame(height: 3)
            .overlay(alignment: .leading) {
                GeometryReader { g in Capsule().fill(.tint).frame(width: g.size.width * fraction) }
            }
            .frame(height: 12)
    }

    private func quotaBar(_ mb: Int) -> some View {
        let fraction = min(1, Double(row.today.active) / (Double(mb) * 1_000_000))
        return HStack(spacing: 6) {
            Capsule().fill(Color.primary.opacity(0.1))
                .frame(height: 3)
                .overlay(alignment: .leading) {
                    GeometryReader { g in
                        Capsule().fill(row.overQuota ? AnyShapeStyle(Color.red) : AnyShapeStyle(.tint))
                            .frame(width: g.size.width * fraction)
                    }
                }
            Text(row.overQuota ? L(.overLimit) : L.bytes(UInt64(mb) * 1_000_000))
                .font(.system(size: 10))
                .foregroundStyle(row.overQuota ? AnyShapeStyle(Color.red) : AnyShapeStyle(.secondary))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: 80, alignment: .leading)  // fixed so every quota bar has the same length
        }
        .frame(height: 12)
    }

    private var limitMenu: some View {
        Menu {
            Picker(L(.dailyLimit), selection: Binding(get: { row.rule.quotaMB ?? 0 },
                                                       set: { model.setQuota($0 == 0 ? nil : $0, for: row.id) })) {
                Text(L(.noLimit)).tag(0)
                Divider()
                ForEach(Self.limits, id: \.self) { Text(L.bytes(UInt64($0) * 1_000_000)).tag($0) }
            }
            .pickerStyle(.inline)
        } label: {
            Image(systemName: "gauge.with.dots.needle.50percent")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(row.rule.quotaMB == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.tint))
                .frame(width: Metrics.controlSize, height: Metrics.controlSize)
                .background(Circle().fill(.quaternary))
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .fixedSize()
        .help(L(.dailyLimit))
        .accessibilityLabel(L(.dailyLimit))
    }
}

enum AppIcon {
    @MainActor private static var cache: [String: NSImage] = [:]

    @MainActor static func view(for id: String) -> some View {
        Group {
            if let image = image(for: id) {
                Image(nsImage: image).resizable().interpolation(.high)
            } else if let g = ProcessGroup.of(id: id) {
                Image(systemName: g.symbol).resizable().scaledToFit().padding(4).foregroundStyle(.secondary)
            } else {
                Image(systemName: "gearshape.2.fill").resizable().scaledToFit().padding(4).foregroundStyle(.secondary)
            }
        }
    }

    @MainActor private static func image(for id: String) -> NSImage? {
        if let hit = cache[id] { return hit }
        guard !AppIdentity.isUnowned(id),
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        cache[id] = icon
        return icon
    }
}
