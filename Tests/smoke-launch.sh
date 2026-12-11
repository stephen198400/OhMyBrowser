#!/bin/bash
# Launch the app on a throwaway profile, open a local page through LaunchServices, and
# verify that it loads again after relaunch. Each run quits through macOS, like ⌘Q.
#   Tests/smoke-launch.sh [path/to/OhMyBrowser.app]
set -euo pipefail
cd "$(dirname "$0")/.."
APP="${1:-build/OhMyBrowser.app}"
APP="$(cd "$(dirname "$APP")" && pwd)/$(basename "$APP")"
EXE="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$APP/Contents/Info.plist")"
TEST_DIR="$(mktemp -d /tmp/cra-smoke.XXXXXX)"
DATA="$TEST_DIR/data"
REPORTS="$HOME/Library/Logs/DiagnosticReports"
APP_PID=""
OPEN_PID=""
cleanup() {
  [ -z "$APP_PID" ] || kill -TERM "$APP_PID" 2>/dev/null || true
  [ -z "$OPEN_PID" ] || kill -TERM "$OPEN_PID" 2>/dev/null || true
  rm -rf "$TEST_DIR"
}
trap cleanup EXIT

fail() {
  echo "Smoke: FAIL: $*" >&2
  tail -35 "$DATA/cra.log" "$TEST_DIR/stderr.log" 2>/dev/null >&2 || true
  exit 1
}

mkdir -p "$DATA"
touch "$TEST_DIR/started"
cat > "$DATA/settings.json" <<'JSON'
{"warnBeforeQuitting":false,"toolbarDefaultMigrated":true,"startOnNewTab":false,"defaultLinkDestination":{"mostRecentSpace":{}}}
JSON
cat > "$TEST_DIR/page.html" <<'HTML'
<!doctype html><title>OhMyBrowser smoke</title><p>Local smoke test</p>
HTML
cat > "$TEST_DIR/quit.js" <<'JXA'
ObjC.import("AppKit");
function run(argv) {
  const app = $.NSRunningApplication.runningApplicationWithProcessIdentifier(Number(argv[0]));
  if (app.isNil() || !app.terminate) throw new Error("the browser did not take the quit event");
}
JXA

run() {
  local what="$1" expected="$2" pid
  shift 2
  open -Wgn -a "$APP" "$@" --env "CRA_DATA_DIR=$DATA" --env CRA_TEST_BACKGROUND=1 \
    --stdout "$TEST_DIR/stdout.log" --stderr "$TEST_DIR/stderr.log" &
  OPEN_PID=$!
  for _ in $(seq 120); do
    kill -0 "$OPEN_PID" 2>/dev/null || fail "$what: app exited during launch"
    if [ -f "$DATA/cra.log" ]; then
      pid="$(sed -nE 's/.* starts, pid ([0-9]+)$/\1/p' "$DATA/cra.log" | head -1)"
      if [ -n "$pid" ]; then
        APP_PID="$pid"
        grep -Eq "$expected" "$DATA/cra.log" && break
      fi
    fi
    sleep 0.5
  done
  [ -n "$APP_PID" ] && grep -Eq "$expected" "$DATA/cra.log" || fail "$what: expected event missing after 60 s"
  osascript -l JavaScript "$TEST_DIR/quit.js" "$APP_PID" >/dev/null || fail "$what: quit request failed"
  for _ in $(seq 60); do
    kill -0 "$APP_PID" 2>/dev/null || break
    sleep 0.5
  done
  kill -0 "$APP_PID" 2>/dev/null && fail "$what: still running 30 s after quitting"
  APP_PID=""
  wait "$OPEN_PID" || fail "$what: LaunchServices reported an error"
  OPEN_PID=""
  grep -q ' Cra quits$' "$DATA/cra.log" || fail "$what: shutdown did not complete"
  mv "$DATA/cra.log" "$TEST_DIR/$what.log"
  echo "Smoke: $what and quits cleanly"
}

run launches ' launch: '
run opens-page ' loaded file: \(HTTP (0|200)\)$' "$TEST_DIR/page.html"
grep -Fq 'page.html' "$DATA/sidebar.json" || fail "the local page was not saved"
run restores-page ' loaded file: \(HTTP (0|200)\)$'
sleep 3  # ReportCrash writes a moment after the process is gone.
CRASHES="$(find "$REPORTS" -maxdepth 1 -name "$EXE*.ips" -newer "$TEST_DIR/started" 2>/dev/null || true)"
[ -z "$CRASHES" ] || fail "crash reports were written: $CRASHES"
echo "Smoke: passed"
