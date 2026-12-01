# Grok Usage Widget

A native macOS Notification Center / desktop widget and menu-bar readout for your Grok Build
limits. It shows the weekly (or monthly) usage pool Grok reports, per-product windows when present,
on-demand spend against a cap, prepaid credit remaining, reset countdowns, and freshness.

The cool cyan treatment is deliberately ready to contrast with the warm-orange Claude widget and
the green Codex widget, making the three easy to distinguish at a glance.

> **Unofficial.** This project is not affiliated with or endorsed by xAI. Grok, Grok Build, and
> SuperGrok are trademarks of xAI. The app reads usage through the Grok CLI (`grok usage --json`,
> or the Agent Client Protocol billing extension on CLIs older than 2.0), but CLI and product
> behavior can still evolve with Grok releases.

## Features

- Weekly SuperGrok / X Premium usage pool, with the actual period Grok reports.
- Per-product windows (Grok Build, Chat, Imagine, Voice, API) when Grok includes percentages.
- On-demand (pay-as-you-go) cap utilization and prepaid remaining credits when those fields are present.
- A small ring widget, a detailed medium widget, and a compact menu-bar summary.
- Manual refresh from the widget or menu, plus background refresh every three minutes.
- Optional notifications at each newly crossed 10% boundary.
- Launch at login, enabled automatically on first run and controllable from the menu.
- No API key or OAuth-token handling in this app. Grok owns authentication.

## How it works

```text
Grok's existing local sign-in
          │
          ▼
grok usage --json (short-lived child process, Grok CLI 2.0 and later)
          │  one JSON object: plan, period, used percent, reset, pay-as-you-go
          │  older CLIs: grok agent --no-leader stdio
          │              initialize → initialized → _x.ai/billing
          ▼
GrokUsage.app
  │ parses only percentages, reset times, labels, plan, and spend totals
  │ ignores every other field and message; stores no raw response
  ▼
~/Library/Application Support/GrokUsage/usage.json  (mode 0600)
          ▲
          │ read-only sandbox path exception
          │
GrokUsageWidget → renders in Notification Center / on the desktop
```

Grok CLI 2.0 removed the `_x.ai/billing` method and added `grok usage --json`, so the app runs that
command first. When the installed CLI does not answer it with a JSON object (a CLI older than 2.0),
the app falls back to Grok Build's Agent Client Protocol: initialize a local JSON-RPC connection,
remain on the documented extension surface, and request `_x.ai/billing`. The app does **not** call
`session/new`, `session/prompt`, login, logout, token refresh, or any conversation API. It does
**not** read `~/.grok/auth.json`.

## Requirements

- macOS 14 or later
- Xcode.app and [XcodeGen](https://github.com/yonaskolb/XcodeGen)
- An installed, current Grok CLI (`grok --version`)
- A Grok sign-in (`grok login`)
- A free Apple ID / Personal Team for local signing

Grok Build subscription limits are the intended data source. API-key-only sessions may not have
the SuperGrok weekly pool for Grok to return.

## Install

From the repository root:

```bash
brew install xcodegen       # once, if needed
./scripts/install.sh        # configure, build, install, and launch
```

Then open Notification Center, choose **Edit Widgets**, and add **Grok Usage** in small or medium
size. Keep `/Applications/GrokUsage.app` installed so launch-at-login remains valid.

If automatic Apple Team detection cannot find your Personal Team:

```bash
./scripts/install.sh YOUR_TEAM_ID
```

The Team ID and absolute home path are written only to generated, gitignored files.

## Verify without building the app

```bash
make check                    # synthetic parser/privacy/notification checks
make live                     # sanitized summary from your real Grok account
./scripts/fetch_usage.sh      # minimal shell-side live check
```

`make live` and `fetch_usage.sh` print percentages and reset summaries to your terminal. They do
not print credentials, account email, account IDs, agent IDs, or raw CLI or ACP output.

## Data shown

Grok currently describes a usage pool with a used percentage and a typed current period (weekly
for unified SuperGrok billing; monthly on some older accounts). Optional `productUsage` entries
add independently labeled rows. The widget renders this data generically, so new products can
appear without a source change. `grok usage --json` (Grok CLI 2.0) reports one pool, with
`usedPercent` (already a percent), `period` and `resetsAt`, and a pay-as-you-go spend limit, which
gets its own row when its mode can spend money.

The menu bar prioritizes the main pool plus the first few labeled product windows to avoid an
unreadably long label. The popover shows every returned window.

## Repository layout

| Path | Purpose |
|---|---|
| `Shared/` | Whitelisting parsers, CLI and ACP process client, model, storage, formatting, alerts |
| `SharedUI/` | Grok-cyan SwiftUI components used by both surfaces |
| `GrokUsageApp/` | Menu-bar agent, refresh loop, login item, notifications |
| `GrokUsageWidget/` | Sandboxed WidgetKit extension and refresh intent |
| `Tools/DataLayerCheck/` | Dependency-free synthetic and live checks |
| `fixtures/` | Entirely fabricated protocol responses; never captured account data |
| `scripts/` | Local configuration, install, and sanitized live check |
| `project.yml` | XcodeGen source of truth |

## Security and privacy

Read [SECURITY.md](SECURITY.md) before installing or modifying the process client. The short
version: the app never reads a token, asks Grok for one, or writes raw CLI or ACP output. Its persisted
schema has no fields for email, account ID, agent ID, credentials, or conversation content, and
its whitelisting parser ignores them.

Before making a private fork public, work through [PUBLIC_RELEASE_CHECKLIST.md](PUBLIC_RELEASE_CHECKLIST.md).

## Development

```bash
make check
./scripts/configure.sh YOUR_TEAM_ID
open GrokUsage.xcodeproj
```

Contributions must use synthetic fixtures. See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE) © 2026 Andres Milioto.
