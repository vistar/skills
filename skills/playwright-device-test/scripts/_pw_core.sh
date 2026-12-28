#!/usr/bin/env bash
# Shared Playwright resolver for the playwright-device-test scripts.
# Source this file, then call pw_resolve_core; use pw_cli / pw_version after.
#
# Picks playwright-core in this order:
#   1. project-local install (resolvable from the current directory)
#   2. newest npx-cache install whose chromium browsers are downloaded
#   3. newest npx-cache install (browsers may be missing)
# Pinning ONE playwright-core keeps device names and browser revisions
# consistent between listing devices and taking screenshots — `npx playwright`
# alone can resolve to different cached versions between runs.

CACHE_ROOT="${PLAYWRIGHT_BROWSERS_PATH:-$HOME/.cache/ms-playwright}"

pw_chromium_installed() { # $1 = playwright-core package dir
  local rev
  rev=$(node -e "
    const b = require(process.argv[1] + '/browsers.json').browsers
      .find((x) => x.name === 'chromium');
    process.stdout.write(b ? b.revision : '');
  " "$1" 2>/dev/null)
  [ -n "$rev" ] && [ -d "$CACHE_ROOT/chromium-$rev" ]
}

pw_resolve_core() {
  PW_CORE=""
  # 1) project-local install
  local loc
  loc=$(node -e "try{process.stdout.write(require.resolve('playwright-core/package.json'))}catch{}" 2>/dev/null)
  if [ -n "$loc" ]; then
    PW_CORE="${loc%/package.json}"
    return 0
  fi
  # 2) npx cache: newest entry with chromium downloaded wins, else plain newest
  local newest="" best="" c
  while IFS= read -r c; do
    [ -z "$newest" ] && newest="$c"
    if [ -z "$best" ] && pw_chromium_installed "$c"; then best="$c"; fi
  done < <(ls -dt "$HOME"/.npm/_npx/*/node_modules/playwright-core 2>/dev/null)
  PW_CORE="${best:-$newest}"
  if [ -z "$PW_CORE" ]; then
    echo "playwright-core not found. Run once: npx -y playwright --version" >&2
    return 1
  fi
}

pw_cli() { node "$PW_CORE/cli.js" "$@"; }

pw_version() { node -e "console.log(require(process.argv[1]).version)" "$PW_CORE/package.json"; }

pw_install_hint() {
  echo "Chromium for Playwright $(pw_version) is not installed. Run once:" >&2
  echo "  npx playwright install chromium" >&2
}
