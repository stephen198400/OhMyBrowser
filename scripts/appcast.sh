#!/bin/bash
# Writes the Sparkle feed installed copies of From check every 8 hours, next to the update
# archive: <dir of the zip>/appcast.xml. The download URL is the archive's name under the
# folder of the app's SUFeedURL (this fork's Cloudflare R2 bucket, docs/release.md), so the
# feed and its archives always sit side by side. The archive is signed with this fork's
# EdDSA key: SPARKLE_PRIVATE_KEY (CI secret), or the "From" key in the login keychain
# (made once with vendor/sparkle/bin/generate_keys --account From).
#   scripts/appcast.sh <OhMyBrowser-x.y.z-build.zip> [OhMyBrowser.app] [release-notes.html]
# CRA_UPDATE_URL overrides the download URL (tests point it at a local server).
set -euo pipefail
cd "$(dirname "$0")/.."
ZIP="${1:?usage: scripts/appcast.sh <update.zip> [OhMyBrowser.app] [release-notes.html]}"
APP="${2:-build/OhMyBrowser.app}"
NOTES="${3:-}"
OUT="$(dirname "$ZIP")/appcast.xml"
SPARKLE_ACCOUNT="${CRA_SPARKLE_ACCOUNT:-From}"

plist() { /usr/libexec/PlistBuddy -c "Print :$1" "$APP/Contents/Info.plist"; }
VERSION="$(plist CFBundleShortVersionString)"
BUILD="$(plist CFBundleVersion)"
MIN_OS="$(plist LSMinimumSystemVersion)"
if [ -n "${CRA_UPDATE_URL:-}" ]; then
  URL="$CRA_UPDATE_URL"
  FEED_URL="$URL"
else
  FEED_URL="$(plist SUFeedURL 2>/dev/null)" ||
    { echo "$APP has no SUFeedURL: build it with CRA_RELEASE=1 (scripts/release.sh)" >&2; exit 1; }
  URL="${FEED_URL%/*}/$(basename "$ZIP")"
fi

SIGN=vendor/sparkle/bin/sign_update
sign_file() {
  if [ -n "${SPARKLE_PRIVATE_KEY:-}" ]; then
    printf '%s' "$SPARKLE_PRIVATE_KEY" | "$SIGN" --ed-key-file - "$1"
  else
    "$SIGN" --account "$SPARKLE_ACCOUNT" "$1"
  fi
}
ENCLOSURE="$(sign_file "$ZIP")"

# Optional Sparkle binary deltas (CRA_DELTA_PREV_APPS: newline-separated paths to old .app bundles):
# cuts update downloads ~85-95% when Cra Framework.framework is unchanged.
DELTAS=""
if [ -n "${CRA_DELTA_PREV_APPS:-}" ] && [ -x vendor/sparkle/bin/BinaryDelta ]; then
  BASE_URL="$(dirname "$URL")"
  DELTA_ENTRIES=""
  while IFS= read -r PREV_APP; do
    [ -n "$PREV_APP" ] && [ -d "$PREV_APP" ] || continue
    PREV_BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$PREV_APP/Contents/Info.plist" 2>/dev/null || true)"
    [ -n "$PREV_BUILD" ] && [ "$PREV_BUILD" != "$BUILD" ] || continue
    DELTA_NAME="Cra$SUFFIX-from-$PREV_BUILD.delta"
    DELTA_PATH="$OUT_DIR/$DELTA_NAME"
    vendor/sparkle/bin/BinaryDelta create "$PREV_APP" "$APP" "$DELTA_PATH" >/dev/null
    DELTA_SIG="$(sign_file "$DELTA_PATH")"
    DELTA_ENTRIES="$DELTA_ENTRIES
        <enclosure url=\"$BASE_URL/$DELTA_NAME\" sparkle:deltaFrom=\"$PREV_BUILD\" type=\"application/octet-stream\" $DELTA_SIG/>"
  done <<< "$CRA_DELTA_PREV_APPS"
  if [ -n "$DELTA_ENTRIES" ]; then
    DELTAS="
      <sparkle:deltas>$DELTA_ENTRIES
      </sparkle:deltas>"
  fi
fi

DESCRIPTION=""
if [ -n "$NOTES" ] && [ -f "$NOTES" ]; then
  DESCRIPTION="
      <description><![CDATA[$(cat "$NOTES")]]></description>"
fi

cat > "$OUT" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>OhMyBrowser</title>
    <link>$FEED_URL</link>
    <item>
      <title>OhMyBrowser $VERSION</title>
      <pubDate>$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
      <sparkle:version>$BUILD</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$MIN_OS</sparkle:minimumSystemVersion>
      <sparkle:fullReleaseNotesLink>https://crabrowser.app/release-notes</sparkle:fullReleaseNotesLink>$DESCRIPTION
      <enclosure url="$URL" type="application/octet-stream" $ENCLOSURE/>$DELTAS
    </item>
  </channel>
</rss>
XML
echo "Wrote $OUT (OhMyBrowser $VERSION, build $BUILD)"
