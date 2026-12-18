import SwiftUI

extension Profile {
    /// The default profile has an empty stored name: show the translated one.
    @MainActor var title: String { name.isEmpty ? L(.defaultProfile) : name }
}

enum AdvancedSheet: String, Identifiable {
    case profiles, schedule, limits
    var id: String { rawValue }
}

/// Grouped form in a scroll view with a Done button; shared by the three Advanced editors.
struct SheetFrame<Content: View>: View {
    let done: () -> Void
    @ViewBuilder var content: Content
    @State private var contentHeight: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                content
                    .formStyle(.grouped)
                    .scrollDisabled(true)
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            Divider()
            HStack {
                Spacer()
                Button(L(.done), action: done).keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: 480, height: contentHeight == 0 ? 520 : min(contentHeight + 61, 640))  // content + Done bar, scrolls beyond 640
    }
}

@MainActor private func trashButton(_ action: @escaping () -> Void) -> some View {
    Button(role: .destructive, action: action) { Image(systemName: "trash") }
        .buttonStyle(.borderless)
        .help(L(.delete))
        .accessibilityLabel(L(.delete))
}

/// One-line warning with the permission button, shown in a sheet when Wi-Fi names are used without Location access.
private struct LocationWarning: View {
    let model: AppModel
    var body: some View {
        if !model.network.locationAuthorized {
            Section {
                LabeledContent {
                    Button(L(.allowLocation)) { model.network.requestLocation() }
                } label: {
                    Label(L(.locationNeeded), systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
            }
        }
    }
}

// MARK: Profiles

struct ProfilesEditor: View {
    let model: AppModel
    let done: () -> Void

    var body: some View {
        SheetFrame(done: done) {
            Form {
                if !model.markedNetworks.isEmpty { LocationWarning(model: model) }
                Section {
                    Picker(L(.activeProfile), selection: Binding(get: { model.selectedProfileID }, set: { model.selectProfile($0) })) {
                        ForEach(model.profiles) { Text($0.title).tag($0.id) }
                    }
                } footer: {
                    Text(L(.profileHint))
                }
                Section(L(.profiles)) {
                    ForEach(model.profiles) { p in
                        HStack {
                            if p.isDefault {
                                Text(p.title)
                                Spacer()
                            } else {
                                TextField(L(.name), text: Binding(get: { p.name }, set: { model.renameProfile(p.id, to: $0) }), prompt: Text(L(.name)))
                                    .labelsHidden()
                                trashButton { model.deleteProfile(p.id) }
                            }
                        }
                    }
                    Button { model.addProfile(name: L(.profile) + " \(model.profiles.count + 1)") } label: {
                        Label(L(.add), systemImage: "plus")
                    }
                }
                Section(L(.networkProfiles)) {
                    assignment(NetKey.hotspot, label: L(.reasonHotspot), symbol: "personalhotspot")
                    ForEach(model.markedNetworks, id: \.self) { assignment(NetKey.ssid($0), label: $0, symbol: "wifi") }
                }
            }
        }
    }

    private func assignment(_ key: String, label: String, symbol: String) -> some View {
        Picker(selection: Binding<UUID?>(get: { model.networkProfiles[key].flatMap(UUID.init(uuidString:)) },
                                          set: { model.assignProfile($0, toNetwork: key) })) {
            Text(L(.noneChoice)).tag(UUID?.none)
            Divider()
            ForEach(model.profiles) { Text($0.title).tag(UUID?.some($0.id)) }
        } label: {
            Label(label, systemImage: symbol)
        }
    }
}

// MARK: Schedule

struct ScheduleEditor: View {
    let model: AppModel
    let done: () -> Void
    @State private var entries: [ScheduleEntry]

    /// `initial` (screenshots) shows sample entries without touching the model or defaults.
    init(model: AppModel, done: @escaping () -> Void, initial: [ScheduleEntry]? = nil) {
        self.model = model
        self.done = done
        _entries = State(initialValue: initial ?? model.schedule)
    }

    var body: some View {
        SheetFrame(done: done) {
            Form {
                ForEach($entries) { $e in
                    Section {
                        ScheduleRow(entry: $e, profiles: model.profiles) { entries.removeAll { $0.id == e.id } }
                    }
                }
                Section {
                    Button {
                        entries.append(ScheduleEntry(weekdays: [2, 3, 4, 5, 6], start: 9 * 60, end: 17 * 60))
                    } label: {
                        Label(L(.add), systemImage: "plus")
                    }
                } footer: {
                    Text(L(.scheduleHint))
                }
            }
        }
        .onChange(of: entries) { _, new in model.saveSchedule(new) }
    }
}

private struct ScheduleRow: View {
    @Binding var entry: ScheduleEntry
    let profiles: [Profile]
    let delete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Toggle(L(.schedule), isOn: $entry.enabled).labelsHidden().toggleStyle(.switch).controlSize(.small)
                Picker(L(.schedule), selection: $entry.action) {
                    Text(L(.actionOn)).tag(ScheduleEntry.Action.on)
                    Text(L(.actionOff)).tag(ScheduleEntry.Action.off)
                }
                .labelsHidden()
                .fixedSize()
                Spacer()
                trashButton(delete)
            }
            WeekdayPicker(days: $entry.weekdays)
            if entry.weekdays.isEmpty { hint(L(.noDaysWarning), "exclamationmark.triangle.fill", .orange) }
            HStack {
                DatePicker(L(.startTime), selection: time($entry.start), displayedComponents: .hourAndMinute)
                Spacer(minLength: 16)
                DatePicker(L(.endTime), selection: time($entry.end), displayedComponents: .hourAndMinute)
            }
            if entry.start == entry.end { hint(L(.allDayHint), "clock", .secondary) }
            if entry.action == .on {
                Picker(L(.profile), selection: $entry.profileID) {
                    Text(L(.keepProfile)).tag(UUID?.none)
                    Divider()
                    ForEach(profiles) { Text($0.title).tag(UUID?.some($0.id)) }
                }
            }
        }
        .padding(.vertical, 4)
        .opacity(entry.enabled ? 1 : 0.55)
    }

    private func hint(_ text: String, _ symbol: String, _ color: Color) -> some View {
        Label(text, systemImage: symbol).font(.caption).foregroundStyle(color)
    }

    /// Minutes since midnight <-> a date today, for the time pickers.
    private func time(_ minutes: Binding<Int>) -> Binding<Date> {
        Binding(get: { Calendar.current.date(bySettingHour: minutes.wrappedValue / 60, minute: minutes.wrappedValue % 60, second: 0, of: Date())! },
                set: { let c = Calendar.current.dateComponents([.hour, .minute], from: $0); minutes.wrappedValue = c.hour! * 60 + c.minute! })
    }
}

/// Seven round day buttons in the calendar's week order, with the chosen language's one-letter names.
private struct WeekdayPicker: View {
    @Binding var days: Set<Int>

    var body: some View {
        var cal = Calendar.current
        cal.locale = L.lang.locale
        let first = cal.firstWeekday
        let order = (0..<7).map { (first - 1 + $0) % 7 + 1 }
        return HStack(spacing: 0) {
            ForEach(order, id: \.self) { d in
                let on = days.contains(d)
                Button {
                    if on { days.remove(d) } else { days.insert(d) }
                } label: {
                    Text(cal.veryShortWeekdaySymbols[d - 1])
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(on ? Color.white : Color.primary)
                        .frame(width: Metrics.controlSize - 2, height: Metrics.controlSize - 2)
                        .background(Circle().fill(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(cal.standaloneWeekdaySymbols[d - 1])
                .accessibilityAddTraits(on ? .isSelected : [])
                .frame(maxWidth: .infinity)
            }
        }
    }
}

// MARK: Limits

struct LimitsEditor: View {
    let model: AppModel
    let done: () -> Void
    @State private var entries: [NetworkLimit]

    init(model: AppModel, done: @escaping () -> Void, initial: [NetworkLimit]? = nil) {
        self.model = model
        self.done = done
        _entries = State(initialValue: initial ?? model.limits)
    }

    var body: some View {
        SheetFrame(done: done) {
            Form {
                if entries.contains(where: { $0.scope.hasPrefix("ssid:") }) { LocationWarning(model: model) }
                ForEach($entries) { $l in
                    Section {
                        LimitRow(limit: $l, scopes: scopes(including: l.scope), used: model.limitUsage(l)) {
                            entries.removeAll { $0.id == l.id }
                        }
                    }
                }
                Section {
                    Button { entries.append(NetworkLimit(scope: NetworkLimit.activeScope, period: .month, mb: 5000)) } label: {
                        Label(L(.add), systemImage: "plus")
                    }
                }
            }
        }
        .onChange(of: entries) { _, new in model.saveLimits(new) }
    }

    /// "Active", hotspot and every marked network; a scope that is no longer marked stays selectable.
    private func scopes(including current: String) -> [(id: String, label: String)] {
        var out = [(NetworkLimit.activeScope, L(.scopeActive)), (NetKey.hotspot, L(.reasonHotspot))]
            + model.markedNetworks.map { (NetKey.ssid($0), $0) }
        if !out.contains(where: { $0.0 == current }) { out.append((current, String(current.drop(while: { $0 != ":" }).dropFirst()))) }
        return out
    }
}

private struct LimitRow: View {
    @Binding var limit: NetworkLimit
    let scopes: [(id: String, label: String)]
    let used: UInt64
    let delete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Toggle(L(.dataLimits), isOn: $limit.enabled).labelsHidden().toggleStyle(.switch).controlSize(.small)
                Picker(L(.appliesTo), selection: $limit.scope) {
                    ForEach(scopes, id: \.id) { Text($0.label).tag($0.id) }
                }
                .labelsHidden()
                Spacer(minLength: 0)
                trashButton(delete)
            }
            Picker(L(.period), selection: $limit.period) {
                ForEach(Period.allCases) { Text(title($0)).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            HStack {
                Text(L(.amount))
                Spacer()
                LimitAmount(mb: $limit.mb)
            }
            Stepper(L(.warnAt, limit.warnPercent), value: $limit.warnPercent, in: 50...95, step: 5)
            if limit.mb > 0 { usage }
        }
        .padding(.vertical, 4)
        .opacity(limit.enabled ? 1 : 0.55)
    }

    private var usage: some View {
        let full = used >= limit.bytes
        let fraction = min(1, Double(used) / Double(limit.bytes))
        return VStack(alignment: .leading, spacing: 4) {
            Group {
                if full { ProgressView(value: fraction).tint(.red) } else { ProgressView(value: fraction) }
            }
            Text(L(.usedOf, L.bytes(used), L.bytes(limit.bytes)))
                .font(.caption.monospacedDigit())
                .foregroundStyle(full ? AnyShapeStyle(Color.red) : AnyShapeStyle(.secondary))
        }
    }

    private func title(_ p: Period) -> String {
        switch p { case .day: L(.day); case .week: L(.week); case .month: L(.month) }
    }
}

/// Number field with an MB / GB switch; the limit is stored in MB.
private struct LimitAmount: View {
    @Binding var mb: Int
    @State private var gb: Bool

    init(mb: Binding<Int>) {
        _mb = mb
        _gb = State(initialValue: mb.wrappedValue >= 1000 && mb.wrappedValue % 1000 == 0)
    }

    var body: some View {
        HStack(spacing: 6) {
            TextField(L(.amount), value: amount, format: .number.precision(.fractionLength(0...2)))
                .labelsHidden()
                .multilineTextAlignment(.trailing)
                .frame(width: 80)
            Picker(L(.amount), selection: $gb) {
                Text("MB").tag(false)
                Text("GB").tag(true)
            }
            .labelsHidden()
            .fixedSize()
        }
    }

    private var amount: Binding<Double> {
        Binding(get: { gb ? Double(mb) / 1000 : Double(mb) },
                set: { mb = max(0, Int(($0 * (gb ? 1000 : 1)).rounded())) })
    }
}
