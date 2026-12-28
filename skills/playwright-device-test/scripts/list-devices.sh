#!/usr/bin/env bash
# Print device names for the Playwright version this skill's scripts use.
# Device names differ between Playwright versions ("iPhone 17" only exists in
# newer releases), so always list before using --device="...".
#
# Usage: list-devices.sh [substring]
#   list-devices.sh            all portrait device names
#   list-devices.sh iphone     names containing "iphone"
set -uo pipefail
source "$(dirname "$0")/_pw_core.sh"
pw_resolve_core || exit 1

filter="${1:-}"
echo "Playwright $(pw_version) devices:" >&2
node -e '
const [pwcore, filter] = process.argv.slice(1);
const d = require(pwcore).devices;
let keys = Object.keys(d).filter((k) => !k.endsWith(" landscape"));
if (filter) keys = keys.filter((k) => k.toLowerCase().includes(filter.toLowerCase()));
console.log(keys.join("\n"));
' "$PW_CORE" "$filter"
