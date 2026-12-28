#!/usr/bin/env bash
# Capture full-page screenshots of a URL across several device profiles.
# Each device is shot in BOTH orientations: portrait and, when a
# "<device> landscape" profile exists in the installed Playwright version,
# landscape too. Desktop profiles have no landscape variant and are shot once.
#
# Usage: device-shots.sh <url> <outdir> <device> [device...]
# Example:
#   device-shots.sh https://mysite.ddev.site shots "iPhone 17" "Pixel 9" "Galaxy Tab S9"
#
# Env:
#   PW_ORIENTATIONS   both (default) | portrait — skip landscape shots
#   PW_WAIT_MS        settle time before the shot in ms (default 3000)
#   PW_LOAD_STORAGE   storage state file from --save-storage (logged-in session)
set -u
source "$(dirname "$0")/_pw_core.sh"
pw_resolve_core || exit 1

usage="usage: device-shots.sh <url> <outdir> <device> [device...]"
url="${1:?${usage}}"
outdir="${2:?${usage}}"
shift 2
[ $# -ge 1 ] || { echo "${usage}" >&2; exit 1; }

mkdir -p "$outdir"
wait_ms="${PW_WAIT_MS:-3000}"
orientations="${PW_ORIENTATIONS:-both}"

slug() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//'; }

loadargs=()
[ -n "${PW_LOAD_STORAGE:-}" ] && loadargs=(--load-storage="$PW_LOAD_STORAGE")

# Device default engines: iOS/iPadOS profiles -> webkit (real Safari on iOS),
# Android and desktop profiles -> chromium. Screenshot runs headless, so
# chromium needs the chromium-headless-shell binary.
browser_for_device() {
  node -e "const d=require(process.argv[1]).devices[process.argv[2]]; process.stdout.write((d&&d.defaultBrowserType)||'chromium')" "$PW_CORE" "$1"
}

browser_installed() { # $1 = browser type -> revision dir present in cache?
  local key dir
  case "$1" in
    chromium) key="chromium-headless-shell"; dir="chromium_headless_shell" ;;
    firefox)  key="firefox";                 dir="firefox" ;;
    webkit)   key="webkit";                  dir="webkit" ;;
    *)        key="chromium";                dir="chromium" ;;
  esac
  local rev
  rev=$(node -e "const b=require(process.argv[1]+'/browsers.json').browsers.find(x=>x.name===process.argv[2]); process.stdout.write(b?b.revision:'')" "$PW_CORE" "$key")
  [ -n "$rev" ] && [ -d "$CACHE_ROOT/$dir-$rev" ]
}

has_device() {
  [ -n "$(node -e "process.stdout.write(require(process.argv[1]).devices[process.argv[2]]?'y':'')" "$PW_CORE" "$1")" ]
}

# Expand the plan: add the landscape profile for each device that has one.
# A profile explicitly ending in " landscape" is kept as-is (no double suffix).
plan=()
for device in "$@"; do
  if [ "$orientations" != "portrait" ] && has_device "$device landscape"; then
    plan+=("$device" "$device landscape")
  else
    plan+=("$device")
  fi
done

failed=0
for device in "${plan[@]}"; do
  file="$outdir/$(slug "$device").png"
  echo "==> $device -> $file"
  bt=$(browser_for_device "$device")
  if ! browser_installed "$bt"; then
    echo "!! $device needs the '$bt' browser, not installed for Playwright $(pw_version)." >&2
    echo "   Run once: npx playwright install $bt" >&2
    failed=1
    continue
  fi
  if ! err=$(pw_cli screenshot --device="$device" --full-page --ignore-https-errors \
        --wait-for-timeout="$wait_ms" "${loadargs[@]+"${loadargs[@]}"}" \
        "$url" "$file" 2>&1); then
    if grep -qi "unknown device" <<<"$err"; then
      echo "!! $device: unknown device name — run list-devices.sh for valid names" >&2
    else
      echo "!! $device failed:" >&2
      tail -5 <<<"$err" >&2
    fi
    failed=1
  fi
done

ls -1 "$outdir"/*.png 2>/dev/null || true
exit $failed
