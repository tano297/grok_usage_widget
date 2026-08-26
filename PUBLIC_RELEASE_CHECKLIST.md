# Private-to-public release checklist

Changing repository visibility exposes more than the current default branch. Complete this list
from a fresh clone before making the repository public.

## Source and history

- [ ] Review every tracked path with `git ls-files`, including dotfiles and workflow files.
- [ ] Scan the full Git object database and all refs with at least two secret scanners.
- [ ] Search every commit for emails, home directories, Apple Team IDs, account IDs, agent IDs,
      tokens, cookies, authorization headers, and captured live JSON.
- [ ] Confirm generated `.xcodeproj`, entitlements, `usage.json`, logs, `.env*`, and DerivedData were
      never committed—not merely deleted in a later commit.
- [ ] Inspect fixture provenance; every fixture must be synthetic.
- [ ] If anything sensitive ever entered history, rotate it first, then rewrite all affected refs
      and verify again from a fresh clone.

## Images, artifacts, and metadata

- [ ] Inspect screenshots for menu-bar items, usernames, paths, account plan details, notifications,
      window titles, QR codes, and other identifying context.
- [ ] Strip image metadata and verify the final files independently.
- [ ] Review GitHub Actions logs, caches, and artifacts; delete any run containing sensitive output.
- [ ] Review releases, packages, wikis, discussions, issues, pull requests, comments, and attachments.

## GitHub settings

- [ ] Confirm the intended owner, repository name, description, homepage, topics, and license.
- [ ] Delete stale branches and tags; visibility changes can expose them too.
- [ ] Enable secret scanning, push protection, Dependabot alerts, and private vulnerability reporting
      where available.
- [ ] Set minimal workflow token permissions and review every installed GitHub App/deploy key.
- [ ] Add branch protection/rulesets for the default branch.
- [ ] Verify there are no Actions variables, environments, repository secrets, webhooks, or pages
      deployments that should be removed before public release.

## Product and legal

- [ ] Re-test installation from a clean macOS user account.
- [ ] Confirm the current Grok CLI still supports `_x.ai/billing` over `grok agent stdio`.
- [ ] Confirm README, SECURITY.md, and LICENSE still match the shipped behavior.
