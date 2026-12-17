#!/bin/bash
# Installs a freshly built Android app on the running emulator, opens it like a tap on its icon and checks that it
# stays up: nobody tries a build by hand before tools/client-watch.php (orneos.eu) publishes it. CI only (needs adb).
# Usage: scripts/smoke-android.sh <apk> <package>. Leaves smoke-<package>.png (screen) and .log next to it.
set -euo pipefail
APK="${1:?apk}"; PKG="${2:?package}"
LOG="smoke-$PKG.log"
fail() {
    echo "smoke test failed ($PKG): $1" >&2
    adb logcat -d > "$LOG" 2>/dev/null || true
    grep -A40 -E "FATAL EXCEPTION|Fatal signal|ANR in $PKG" "$LOG" | head -80 >&2 || tail -n 60 "$LOG" >&2 || true
    adb exec-out screencap -p > "smoke-$PKG.png" 2>/dev/null || true
    exit 1
}
adb install -r -g "$APK" || fail "the app does not install"
ACTIVITY=$(adb shell cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.LAUNCHER "$PKG" | tr -d '\r' | tail -1)
[[ "$ACTIVITY" == "$PKG"/* ]] || fail "no icon to open it with ($ACTIVITY)"
start() {
    adb logcat -c || true
    # A clean task: the browser opened to sign in stays on top of the app's own, and would come back instead of the app
    local out; out=$(adb shell am start -W --activity-clear-task -n "$ACTIVITY" | tr -d '\r'); echo "$out"
    [[ "$out" == *"Status: ok"* ]] || fail "does not open"
    for _ in $(seq "${SMOKE_SECONDS:-40}"); do
        sleep 1
        [ -n "$(adb shell pidof "$PKG" | tr -d '\r')" ] || fail "the app quit by itself"
    done
    adb logcat -d > "$LOG"
    if grep -A3 -E "FATAL EXCEPTION|Fatal signal" "$LOG" | grep -qF "$PKG"; then fail "the app crashed"; fi
    if grep -qF "ANR in $PKG" "$LOG"; then fail "the app froze"; fi
    # A screen of the app was drawn. Not "is in front": Meet opens the browser to sign in
    grep -qF "Displayed $PKG/" "$LOG" || fail "no screen of the app was shown"
}
start
adb exec-out screencap -p > "smoke-$PKG.png"
adb shell am force-stop "$PKG"
start # again, with the data of the first start
echo "smoke test passed: $PKG opens and stays open ($ACTIVITY)"
