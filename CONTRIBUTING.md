# Contributing

Thanks for helping improve Grok Usage.

## Before opening a change

1. Run `make check`.
2. If UI code changed, generate the Xcode project and build both the app and widget targets.
3. Keep the CLI client on `grok usage --json`, and the fallback ACP client on `initialize` /
   `initialized` / `_x.ai/billing`. Do not add `session/new` or other conversation methods.
4. Preserve the parser's whitelist boundary: do not persist a raw response or add broad
   `[String: Any]` storage.

## Test data rules

- Fixtures must be hand-authored and obviously synthetic.
- Never commit output from `make live`, `scripts/fetch_usage.sh`, Grok logs, `usage.json`, auth
  files, generated entitlements, generated Xcode projects, or screenshots containing personal UI.
- Use reserved domains such as `example.test` for fake addresses.
- Do not include real account, agent, session, or conversation IDs.

## Pull requests

Explain the behavior change, privacy impact, and checks run. Changes to `Shared/UsageClient.swift`,
the persisted snapshot model, entitlements, install scripts, or GitHub Actions should receive an
explicit security review.
