#!/bin/bash
# Generates the two machine-specific build artifacts. They are gitignored so a Team ID or home
# directory can never enter repository history.
set -euo pipefail
cd "$(dirname "$0")/.."

TEAM="${1:-}"
if [ -z "$TEAM" ]; then
  TEAM=$(security find-certificate -c "Apple Development" -p 2>/dev/null \
        | openssl x509 -noout -subject -nameopt sep_multiline,utf8 2>/dev/null \
        | awk -F= '/OU=/{gsub(/ /,"",$2); print $2; exit}')
fi
[ -n "$TEAM" ] || { echo "error: no Apple Team ID; sign in to Xcode or pass one explicitly" >&2; exit 1; }

DIR="$HOME/Library/Application Support/GrokUsage"
TEMPLATE="GrokUsageWidget/GrokUsageWidget.entitlements.template"
ENT="GrokUsageWidget/GrokUsageWidget.entitlements"

sed "s#__GROK_USAGE_DIR__#${DIR}#g" "$TEMPLATE" > "$ENT"
DEVELOPMENT_TEAM="$TEAM" xcodegen generate >/dev/null

echo "Configured local signing and widget access."
echo "Generated files are gitignored."
