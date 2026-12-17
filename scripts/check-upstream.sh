#!/bin/bash
# Looks for new official releases. Prints what changed; with --write, bumps versions.env.
# A bump is then built (scripts/build-*), tested, and published (tools/client-release.php).
set -euo pipefail
cd "$(dirname "$0")/.."
. ./versions.env
# Highest final release of a repo (no rc/beta). The name in front of the number changes over time: Android went from
# stable-35.0.2 to 35.1.0 and Talk from v25.0.2 to 25.1.0 in November 2026, and looking only for the old form
# answered "up to date" for a month. So the number alone decides, whatever the prefix (none, "v" or "stable-").
latest() { # repo (nextcloud/<repo>, or owner/repo), current tag (never goes back below it)
    local repo="$1"; [[ "$repo" == */* ]] || repo="nextcloud/$repo"
    local tags; tags=$(git ls-remote --tags --refs "https://github.com/$repo.git" | sed 's#.*refs/tags/##')
    { echo "$2"; echo "$tags"; } | grep -E '^(v|stable-)?[0-9]+\.[0-9]+\.[0-9]+$' \
        | awk '{ n = $0; sub(/^(v|stable-)/, "", n); print n, $0 }' | sort -s -k1,1V | awk '$1 != last { tag = $2; last = $1 } END { print tag }'
}
NEW_DESKTOP=$(latest desktop "$DESKTOP_TAG")
NEW_ANDROID=$(latest android "$ANDROID_TAG")
NEW_TALK=$(latest talk-android "$TALK_TAG")
NEW_TALK_DESKTOP=$(latest talk-desktop "$TALK_DESKTOP_TAG")
NEW_PASSWORDS=$(latest hegocre/NextcloudPasswords "$PASSWORDS_TAG")
changed=0
[ "$NEW_DESKTOP" != "$DESKTOP_TAG" ] && { echo "desktop: $DESKTOP_TAG -> $NEW_DESKTOP"; changed=1; }
[ "$NEW_ANDROID" != "$ANDROID_TAG" ] && { echo "android: $ANDROID_TAG -> $NEW_ANDROID"; changed=1; }
[ "$NEW_TALK" != "$TALK_TAG" ] && { echo "talk: $TALK_TAG -> $NEW_TALK"; changed=1; }
[ "$NEW_TALK_DESKTOP" != "$TALK_DESKTOP_TAG" ] && { echo "talk-desktop: $TALK_DESKTOP_TAG -> $NEW_TALK_DESKTOP"; changed=1; }
[ "$NEW_PASSWORDS" != "$PASSWORDS_TAG" ] && { echo "passwords: $PASSWORDS_TAG -> $NEW_PASSWORDS"; changed=1; }
if [ "$changed" = 1 ] && [ "${1:-}" = "--write" ]; then
    sed -i "s/^DESKTOP_TAG=.*/DESKTOP_TAG=$NEW_DESKTOP/; s/^ANDROID_TAG=.*/ANDROID_TAG=$NEW_ANDROID/; s/^TALK_TAG=.*/TALK_TAG=$NEW_TALK/; s/^TALK_DESKTOP_TAG=.*/TALK_DESKTOP_TAG=$NEW_TALK_DESKTOP/; s/^PASSWORDS_TAG=.*/PASSWORDS_TAG=$NEW_PASSWORDS/" versions.env
    # A new official tag brings its own versionCode; the overlay increment starts over
    [ "$NEW_ANDROID" != "$ANDROID_TAG" ] && sed -i 's/^ANDROID_REVISION=.*/ANDROID_REVISION=0/' versions.env
    [ "$NEW_TALK" != "$TALK_TAG" ] && sed -i 's/^TALK_REVISION=.*/TALK_REVISION=0/' versions.env
    [ "$NEW_PASSWORDS" != "$PASSWORDS_TAG" ] && sed -i 's/^PASSWORDS_REVISION=.*/PASSWORDS_REVISION=0/' versions.env
fi
[ "$changed" = 0 ] && echo "up to date (desktop $DESKTOP_TAG, android $ANDROID_TAG, talk $TALK_TAG, talk-desktop $TALK_DESKTOP_TAG, passwords $PASSWORDS_TAG)"
exit 0
