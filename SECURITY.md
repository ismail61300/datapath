# Security

DataPath ships no third-party code. Its only network request is the optional update check against the
GitHub releases API, plus the release download when you click *Install and Restart* (installed only if
signed by the same developer team). It installs a Network Extension content filter that sees which app
opens each connection and how many bytes flow, so a vulnerability report matters.

Report issues privately through GitHub: **Security → Report a vulnerability** on this repository.
Please do not open a public issue for security problems. Expect a first reply within a week.

Only the latest release is supported.
