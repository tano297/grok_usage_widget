#!/bin/bash
# Checks prerequisites, configures local signing, builds, installs, and launches Grok Usage.
set -euo pipefail
cd "$(dirname "$0")/.."

say()  { printf "\033[1;36m▸ %s\033[0m\n" "$1"; }
warn() { printf "\033[1;33m! %s\033[0m\n" "$1"; }
die()  { printf "\033[1;31m✗ %s\033[0m\n" "$1" >&2; exit 1; }

[ "$(uname)" = "Darwin" ] || die "macOS only."
XCODE="/Applications/Xcode.app"
[ -d "$XCODE" ] || die "Xcode.app is required. Install it, open it once, then re-run."
DEV="$XCODE/Contents/Developer"

find_grok() {
  local candidate directory grok_home
  if [ -n "${GROK_BIN:-}" ] && [ -x "$GROK_BIN" ]; then
    printf '%s\n' "$GROK_BIN"
    return 0
  fi
  grok_home="${GROK_HOME:-$HOME/.grok}"
  for candidate in \
    "$grok_home/bin/grok" \
    "$HOME/.grok/bin/grok" \
    "$HOME/.local/bin/grok" \
    "$HOME/.bun/bin/grok" \
    "/opt/homebrew/bin/grok" \
    "/usr/local/bin/grok"; do
    if [ -x "$candidate" ]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  while IFS= read -r directory; do
    [ -n "$directory" ] || continue
    candidate="$directory/grok"
    if [ -x "$candidate" ]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done < <(printf '%s' "${PATH:-}" | tr ':' '\n')
  return 1
}

GROK_PATH="$(find_grok || true)"
if [ -n "$GROK_PATH" ]; then
  say "Grok CLI: $GROK_PATH"
else
  warn "Grok CLI not found. Install Grok Build and sign in with 'grok login' before using the widget."
fi

if ! command -v xcodegen >/dev/null 2>&1; then
  command -v brew >/dev/null 2>&1 || die "XcodeGen is required. Install Homebrew, then run: brew install xcodegen"
  say "Installing XcodeGen…"
  brew install xcodegen
fi

TEAM="${1:-}"
if [ -z "$TEAM" ]; then
  TEAM=$(security find-certificate -c "Apple Development" -p 2>/dev/null \
        | openssl x509 -noout -subject -nameopt sep_multiline,utf8 2>/dev/null \
        | awk -F= '/OU=/{gsub(/ /,"",$2); print $2; exit}')
fi
[ -n "$TEAM" ] || die "No Apple Team ID found. Sign in to Xcode Settings ▸ Accounts, then re-run."

./scripts/configure.sh "$TEAM" >/dev/null
say "Configured project."

say "Building…"
LOG="$(mktemp -t grokusage_build.XXXX.log)"
if ! DEVELOPER_DIR="$DEV" xcodebuild -project GrokUsage.xcodeproj -scheme GrokUsage \
      -configuration Debug -destination 'platform=macOS' -allowProvisioningUpdates build \
      >"$LOG" 2>&1; then
  tail -30 "$LOG"
  die "Build failed — full log: $LOG"
fi
rm -f "$LOG"

APP=$(find "$HOME/Library/Developer/Xcode/DerivedData" -maxdepth 5 -name GrokUsage.app \
      -path "*/Build/Products/Debug/*" 2>/dev/null | head -1)
[ -n "$APP" ] || die "Could not locate the built GrokUsage.app."

say "Installing to /Applications…"
pkill -f "/Applications/GrokUsage.app/Contents/MacOS/GrokUsage" 2>/dev/null || true
sleep 1
rm -rf /Applications/GrokUsage.app
cp -R "$APP" /Applications/GrokUsage.app
LSREG="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
[ -x "$LSREG" ] && "$LSREG" -f /Applications/GrokUsage.app 2>/dev/null || true

say "Launching…"
open /Applications/GrokUsage.app

cat <<'EOF'

✓ Installed.
  Open Notification Center → Edit Widgets → add “Grok Usage”.
  The menu-bar gauge provides live limits, refresh, notifications, and launch-at-login settings.
EOF
