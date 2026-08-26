#!/bin/bash
# Prints the same minimal billing summary the app requests from `grok agent stdio`.
# No credential is read by this script and raw responses are never written to disk.
set -euo pipefail

find_grok() {
  local candidate grok_home
  if [ -n "${GROK_BIN:-}" ] && [ -x "$GROK_BIN" ]; then
    printf '%s\n' "$GROK_BIN"
    return 0
  fi
  grok_home="${GROK_HOME:-$HOME/.grok}"
  for candidate in "$grok_home/bin/grok" "$HOME/.grok/bin/grok" "$HOME/.local/bin/grok" \
                   "/opt/homebrew/bin/grok" "/usr/local/bin/grok"; do
    if [ -x "$candidate" ]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  command -v grok
}

GROK="$(find_grok)" || { echo "error: grok CLI not found" >&2; exit 1; }
command -v python3 >/dev/null 2>&1 || { echo "error: python3 is required" >&2; exit 1; }

python3 - "$GROK" <<'PY'
import json, os, select, subprocess, sys, time

grok = sys.argv[1]
proc = subprocess.Popen(
    [grok, "agent", "--no-leader", "stdio"],
    stdin=subprocess.PIPE,
    stdout=subprocess.PIPE,
    stderr=subprocess.DEVNULL,
    env={**os.environ, "NO_COLOR": "1"},
    cwd=os.path.expanduser("~"),
)

def send(obj):
    proc.stdin.write((json.dumps(obj, separators=(",", ":")) + "\n").encode())
    proc.stdin.flush()

def read_id(wanted, deadline):
    buf = b""
    while time.time() < deadline:
        remaining = max(0.05, deadline - time.time())
        ready, _, _ = select.select([proc.stdout], [], [], remaining)
        if proc.stdout not in ready:
            if proc.poll() is not None:
                break
            continue
        chunk = os.read(proc.stdout.fileno(), 65536)
        if not chunk:
            break
        buf += chunk
        while b"\n" in buf:
            raw, buf = buf.split(b"\n", 1)
            if not raw.strip():
                continue
            try:
                obj = json.loads(raw)
            except Exception:
                continue
            if obj.get("id") == wanted:
                return obj
    return None

try:
    send({
        "jsonrpc": "2.0",
        "id": 1,
        "method": "initialize",
        "params": {
            "protocolVersion": 1,
            "clientInfo": {"name": "grok-usage-widget-check", "version": "1.0.0"},
            "clientCapabilities": {"fs": {"readTextFile": False, "writeTextFile": False}, "terminal": False},
        },
    })
    init = read_id(1, time.time() + 15)
    if not init:
        print("error: Grok did not initialize", file=sys.stderr)
        sys.exit(1)
    if "error" in init:
        print("error: Grok could not return usage", file=sys.stderr)
        sys.exit(1)

    send({"jsonrpc": "2.0", "method": "initialized", "params": {}})
    send({"jsonrpc": "2.0", "id": 2, "method": "_x.ai/billing", "params": {}})
    billing = read_id(2, time.time() + 20)
    if not billing:
        print("error: Grok agent ended before returning usage", file=sys.stderr)
        sys.exit(1)
    if "error" in billing:
        print("error: Grok could not return usage")
        sys.exit(0)

    result = billing.get("result") or {}
    config = result.get("config") or {}
    plan = result.get("subscription_tier") or result.get("subscriptionTier") or "unknown"
    percent = config.get("creditUsagePercent")
    period = config.get("currentPeriod") or {}
    reset = period.get("end") or config.get("billingPeriodEnd") or "—"
    prepaid = ((config.get("prepaidBalance") or {}).get("val") or 0)

    print(f"Plan      : {plan}")
    if percent is None and period:
        percent = 0.0
    print(f"Weekly    : {percent if percent is not None else '—'}%")
    print(f"Resets    : {reset}")
    if prepaid:
        print(f"Prepaid   : {prepaid / 100:.2f}")
finally:
    try:
        proc.stdin.close()
    except Exception:
        pass
    proc.terminate()
    try:
        proc.wait(timeout=3)
    except Exception:
        proc.kill()
PY
