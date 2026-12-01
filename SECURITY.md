# Security and privacy

## Credential boundary

Grok Usage does not read or store an xAI API key, Grok OAuth token, refresh token, browser
cookie, Keychain entry, or `~/.grok/auth.json`.

The menu-bar app starts the user's installed `grok usage --json` as a short-lived local child
process with no standard input, reads the one JSON object it prints, and waits for it to exit.
With a Grok CLI older than 2.0, which has no such command, it starts `grok agent --no-leader stdio`
instead, writes three local protocol messages—`initialize`, `initialized`, and
`_x.ai/billing`—then reads the matching billing response and terminates the process. Grok itself
owns authentication and any required xAI communication. The app never implements login, logout,
token refresh, or credential mutation.

The child process receives a minimal environment allowlist plus paths needed to find Grok. The
widget does not receive any process-launch or network capability.

## CLI and ACP output boundary

`grok usage --json` output is decoded into a private raw type that has only the status, plan,
period, used percent, reset time and pay-as-you-go fields; every other field is ignored. A status
other than `ok` becomes a fixed, non-sensitive user message. The client reads at most 1 MB and never
logs, caches, or writes the raw output.

Grok's ACP agent (CLIs older than 2.0) can emit unrelated notifications and an initialization
response containing local machine metadata. The client:

- discards every message except the responses with the initialize and billing request IDs;
- uses the initialize response only as a readiness signal;
- decodes the billing response into a private raw type;
- copies only approved display fields into `UsageSnapshot`;
- never logs, caches, or writes the raw response;
- converts server failures to fixed, non-sensitive user messages.

`UsageSnapshot` can represent only:

- fetched time and stale state;
- plan label;
- quota titles, percentages, reset times, and sanitized product slugs;
- prepaid credit totals when supplied.

It has no field for email, account/workspace ID, agent ID, hostname, auth data, conversation data,
billing history, file path, or arbitrary server error text. Synthetic checks assert that ignored
private-looking fields cannot survive persistence.

## Data at rest

The agent writes one file:

```text
~/Library/Application Support/GrokUsage/usage.json
```

The directory is created with mode `0700` and the file with mode `0600`. It contains the minimal
display snapshot described above. It never contains raw protocol output or credentials.

The sandboxed WidgetKit extension receives a read-only absolute-path exception for that directory.
The path is generated locally. The widget has no network entitlement and no write exception.

## Why the agent is not sandboxed

The menu-bar app must launch the separately installed Grok executable and write the shared
snapshot. The app target is therefore intentionally not sandboxed. Its source contains no general
shell runner: the executable and the fixed `usage --json` and `agent --no-leader stdio` arguments are constructed
internally, and the only configurable executable override is `GROK_BIN` from the launching
environment.

## Network and telemetry

This project adds no analytics, crash reporter, third-party SDK, or direct network request. The
Grok child process may contact xAI to answer `grok usage` or `_x.ai/billing` and follows the user's installed Grok
version and Grok configuration. Review xAI's Grok Build documentation and policies for that
behavior.

## Build identifiers and local paths

`scripts/configure.sh` injects the Apple Team ID and the user's absolute Application Support path
only into generated files:

- `GrokUsage.xcodeproj/`
- `GrokUsageWidget/GrokUsageWidget.entitlements`

Both are ignored by Git. Committed project and entitlement templates contain placeholders only.

## Supported security scope

This repository is an unsigned source distribution for local development signing. It does not yet
claim notarization, managed deployment support, or protection from another process already running
with the same user's privileges.

## Reporting a vulnerability

Do not open a public issue for a suspected secret or exploitable vulnerability. Contact the
maintainer privately first. Rotate any credential that may have been exposed; deleting it from the
latest commit is not sufficient because Git history and CI artifacts can preserve it.
