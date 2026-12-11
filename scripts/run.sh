#!/bin/bash
# Build (if needed) and launch OhMyBrowser. Pass --rebuild to force a build.
set -euo pipefail
cd "$(dirname "$0")/.."
APP=build/OhMyBrowser.app
if [ "${1:-}" = "--rebuild" ] || [ ! -d "$APP" ]; then scripts/build.sh "${2:-release}"; fi
env -u ELECTRON_RUN_AS_NODE open -n "$APP" --args "${@:3}"
