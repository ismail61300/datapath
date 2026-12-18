# Contributing

Bug reports, translations and pull requests are welcome.

- Build and test as described in the README (`xcodegen generate`, then the `test` action). Tests must pass.
- Keep changes focused. Match the existing style: small SwiftUI views, constants in `Metrics`,
  every user-visible string a `K` key with a value for all 11 languages in `Strings.table`.
- Corner radii follow the concentric rule: outer radius = inner radius + padding.
- No third-party dependencies, and no network access beyond the optional update check
  (`UpdateChecker`): this is a deliberate property of the project.
- Changes to the network filter (`DataPathFilter`) need a Developer ID signed build in `/Applications`
  to test; say how you tested.
- Bugs: include your macOS version, the app that misbehaves and what you expected.
