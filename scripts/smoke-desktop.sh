#!/bin/bash
# Starts a freshly built desktop client on a blank profile and checks that it really runs: nobody tries a build by
# hand before tools/client-watch.php (orneos.eu) publishes it. Linux, macOS and Windows (Git Bash), CI only.
# Usage: scripts/smoke-desktop.sh <build number> <command> [arguments…]
# Fails when the client quits within SMOKE_SECONDS, reports another build number, or refuses its own plugins
# (09/12: "Plugin has wrong version", the Windows client closed at every start).
set -euo pipefail
BUILDNR="${1:?build number}"; shift
[ $# -gt 0 ] || { echo "usage: $0 <build number> <command> [arguments…]" >&2; exit 1; }
LOG="orneos-smoke.log" # relative: the same path for Git Bash and the Windows client
rm -f "$LOG"
"$@" --logfile "$LOG" --logflush --logdebug &
PID=$!
ALIVE=1
for _ in $(seq "${SMOKE_SECONDS:-40}"); do
    sleep 1
    kill -0 "$PID" 2>/dev/null || { ALIVE=0; break; }
done
fail() {
    echo "smoke test failed: $1" >&2
    tail -n 60 "$LOG" >&2 2>/dev/null || true
    kill "$PID" 2>/dev/null || true
    exit 1
}
[ "$ALIVE" = 1 ] || fail "the client quit by itself"
[ -s "$LOG" ] || fail "no log written"
grep -qF "build $BUILDNR" "$LOG" || fail "the client is not build $BUILDNR"
if grep -qF "Plugin has wrong version" "$LOG"; then fail "the client refuses its own plugins"; fi
kill "$PID" 2>/dev/null || true
echo "smoke test passed: build $BUILDNR runs"
