# DataPath

A free, open-source data monitor for the Mac menu bar. See which apps use your data, live and over time.
Setting limits is optional: block apps or enforce daily quotas on the networks you choose (phone hotspot,
marked Wi-Fi), in the spirit of TripMode. No account, no tracking, no third-party code.

<p align="center"><img src="docs/screens/panel.png" width="380" alt="DataPath panel"></p>

## Features

**Monitoring**

- **Per-app usage** for today and this month, live, in the menu bar panel, biggest first.
- **Background traffic grouped by itself**: processes that belong to no app are sorted at runtime (signature and path, no lists) into macOS Services, Command-Line Tools or Other; the row lists the busiest processes inside.
- **Menu bar speed**: live upload and download instead of an icon, or today's total, or just an icon; speeds in MB/s or Mbps.
- **Settings in tabs** (General, Monitoring, Limits, Advanced); Monitoring shows today / week / month, top apps, and exports usage as CSV or resets the statistics.
- **Reports** by period and network, and a **Live Monitor** window with speed history.
- **Domains**: the servers each app talks to.

**Limits (optional)**

- **Blocking and daily quotas**: allow or block each app, or give it a daily limit. Usage counts only while
  DataPath is active, like TripMode.
- **Activation modes**: Auto (phone hotspot or a marked Wi-Fi), Marked networks only, Always, Off.
- **Data limits**: a cap per period (day, week, month) for all traffic, for a network or while active;
  warnings, and everything is blocked when the limit is reached.
- **Profiles**: separate sets of app rules, assignable to a hotspot or a Wi-Fi network.
- **Schedule**: turn limits on or off, or switch profile, at set times and weekdays.
- **Notifications** at 80 % of a quota or limit and when it is reached.

**Everything else**

- **AppleScript and Shortcuts**: change mode or profile, read usage and speed.
- Global show/hide shortcut, light/dark theme, accent colour, 11 languages, first-launch tour.
- Optional update check against GitHub Releases (off by default), with one-click install.

Requires macOS 15 or later.

## Install

1. Download `DataPath.dmg` from the [latest release](https://github.com/ismail61300/datapath/releases/latest)
   and drag DataPath to Applications. It must run from `/Applications`: macOS installs the network
   filter only from there.
2. Follow the tour: its Permissions page offers Location (Wi-Fi names), Notifications, the network filter (only needed for limits) and Start at Login; all optional.
3. Approve the filter in System Settings → Privacy & Security, then allow it under General → Login Items &
   Extensions → Network Extensions.

Releases are signed with a Developer ID certificate and notarized by Apple.

Without the network filter DataPath still shows usage; only blocking and quotas need it.

## Permissions

| Permission | Why |
| --- | --- |
| Network filter (system extension) | Blocks apps and cuts open connections. Needs your approval in System Settings. |
| Location | macOS requires it to read the current Wi-Fi name, for "marked networks". Without it, hotspot and Always mode still work. |
| Notifications | Quota and limit alerts. Asked in the tour, or at the first alert. |
| Automation | Only if a script or app drives DataPath through AppleScript; macOS asks the caller. |

DataPath never reads or stores the content of your traffic; the filter sees only which app opens a
connection and how many bytes flow. Usage is kept in `~/Library/Application Support/DataPath/usage.json`
(62 days). Its only network request is the optional update check (Settings → Updates): one HTTPS call to
the GitHub releases API, when you press *Check Now* or, if you turned it on, once a day. Nothing is sent
besides the request itself. *Install and Restart* downloads the release only after you click, and
installs it only if it is signed by the same developer team as the running app.

## How it works, and its limits

- **Usage** comes from `nettop`, run under a watchdog, and is attributed to apps by process id. Helper
  processes are grouped under their app.
- **Blocking** uses a Network Extension content filter (system extension). It matches the signing
  identity of the app that opened the flow, and of the process responsible for it, so Safari's traffic
  (made by a WebKit helper) is blocked as Safari. Open downloads and websockets of a blocked app are cut
  at their next data chunk.
- Two private system interfaces are used: `responsibility_get_pid_responsible_for_pid` (to find the
  responsible app) and `csops` (code-signing identity lookup). The app cannot ship on the Mac App Store, and
  a future macOS release may break them. Please open an issue if something stops working after an update.
- Programs without a bundle identifier (command-line tools, system daemons) are listed but cannot be
  blocked: the filter matches bundle identifiers only.
- Local, multicast and broadcast traffic is never blocked.

## Build

```sh
brew install xcodegen
xcodegen generate          # creates DataPath.xcodeproj from project.yml (not committed)
xcodebuild -project DataPath.xcodeproj -scheme DataPath -configuration Debug CODE_SIGNING_ALLOWED=NO build
xcodebuild -project DataPath.xcodeproj -scheme DataPath -configuration Debug CODE_SIGNING_ALLOWED=NO test
```

An unsigned build shows usage but cannot install the network filter: that needs a Developer ID signed
app in `/Applications` and a team with the Network Extension entitlement. `scripts/release.sh` builds a
signed, notarized `dist/DataPath.dmg` and publishes nothing; see [docs/SIGNING.md](docs/SIGNING.md).

## Translations

UI strings are in `DataPath/Localization/Strings.swift` (en, zh-Hans, hi, es, ar, fr, bn, pt, ru, id, tr).
English is the reference; every key needs a value in all 11 languages (a test checks this). Most
non-English strings are machine translated: corrections by native speakers are very welcome.

## Layout

```
DataPath/App          app delegate, status item and panel, onboarding, screen renderer
DataPath/Model        usage monitor, rules, profiles, schedule, limits, network watcher
DataPath/UI           SwiftUI views (panel, Settings, reports, monitor, domains)
DataPath/Automation   AppleScript and App Intents
DataPathFilter        the Network Extension content filter
Shared                code compiled into both the app and the filter
```

## Contributing and security

See [CONTRIBUTING.md](CONTRIBUTING.md). Report vulnerabilities privately as described in
[SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE)

DataPath is an independent, free, non-commercial open-source project. It is not affiliated with, or endorsed
by, any company or product with a similar name. All product names mentioned belong to their owners.
