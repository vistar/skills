#!/usr/bin/env bash
# aur-lookup.sh — is this package name already taken?
#
# Usage: aur-lookup.sh [-q] <name> [<name> ...]
#
# For every name it checks:
#   Arch Linux repos      — archlinux.org package search, exact name (authoritative for the AUR rules)
#   host repositories     — pacman -Si (exact name) and pacman -Ssq for "<name>-*" variants
#   installed packages    — pacman -Qi
#   AUR                   — RPC v5: exact name, "<name>-*" variants, and packages that provide the name
# and prints a verdict. Read-only; the only network access is https://archlinux.org and
# https://aur.archlinux.org (no redirects followed).
#
#   -q, --quiet   print the verdict lines only
#   -h, --help
#
# Exit status: 0 (the output is the answer, even when the name is taken), 2 on invalid input or missing tools.
# Requires: bash, pacman, curl, jq.
set -uo pipefail

readonly ARCH_API='https://archlinux.org/packages/search/json/'
readonly AUR_RPC='https://aur.archlinux.org/rpc/v5'
readonly host_id=$(sed -n 's/^ID=//p' /etc/os-release 2>/dev/null | tr -d '"')
have() { command -v "$1" >/dev/null 2>&1; }
die() { printf 'error: %s\n' "$*" >&2; exit 2; }
usage() { sed -n '2,/^set -/p' "${BASH_SOURCE[0]}" | sed '$d' | sed 's/^# \{0,1\}//'; }
note() { (( quiet )) || printf '   %s\n' "$*"; }
field() { sed -n "s/^$1 *: //p" <<< "$2"; }

quiet=0 names=()
while (( $# )); do
    case $1 in
        -q|--quiet) quiet=1; shift ;;
        -h|--help) usage; exit 0 ;;
        --) shift; while (( $# )); do names+=("$1"); shift; done ;;
        -*) die "unknown option: $1 (see --help)" ;;
        *) names+=("$1"); shift ;;
    esac
done
(( ${#names[@]} )) || { usage >&2; exit 2; }
for tool in pacman curl jq; do have "$tool" || die "$tool is required"; done

# Names are validated before they are used in a URL or a pacman pattern: both API hosts are constants
# and redirects are not followed, so a validated name cannot send the request anywhere else.
for n in "${names[@]}"; do
    [[ $n =~ ^[A-Za-z0-9@._+][A-Za-z0-9@._+-]*$ ]] || die "invalid package name '$n' (allowed: letters, digits, @ . _ + -; no leading . or -)"
done

fetch() {   # fetch <base URL> [curl options…] — only the two hard-coded https hosts, verified before sending
    local url=$1; shift
    case $url in
        "$ARCH_API"|"$AUR_RPC"/*) ;;
        *) die "refusing to request a URL outside the package databases: $url" ;;
    esac
    curl -fsS --max-time 25 -G "$url" "$@" 2>/dev/null
}
aur_rows() {   # aur_rows <json> <jq filter over one result; $name = queried name> → TSV name version maintainer state votes
    jq -r --arg name "$name" '.results[] | select('"$2"') |
        [.Name, .Version, (.Maintainer // "orphan"), (if .OutOfDate then "OUT-OF-DATE" else "ok" end),
         ((.NumVotes // 0) | tostring)] | @tsv' <<< "$1" 2>/dev/null
}

for name in "${names[@]}"; do
    name=${name,,}
    esc=${name//./\\.}; esc=${esc//+/\\+}
    in_arch='' in_aur='' in_host=''

    # --- Arch Linux official repositories (authoritative for the AUR rules) --------------------------------
    if arch_rows=$(fetch "$ARCH_API" --data-urlencode "name=$name" |
                   jq -r --arg name "$name" '.results[] | select(.pkgname == $name) |
                       [.repo, (.pkgver + "-" + .pkgrel), .pkgdesc, ((.provides // []) | join(" "))] | @tsv'); then
        while IFS=$'\t' read -r r v d p; do
            [[ -n $r ]] || continue
            note "Arch repos   : $r/$name $v — $d"
            [[ -n $p ]] && note "provides     : $p"
            in_arch+="$r/$name $v; "
        done <<< "$arch_rows"
    else
        note "Arch repos   : lookup failed (network) — check https://archlinux.org/packages/?name=$name"
    fi

    # --- repositories configured on this host -----------------------------------------------------------
    if repo_info=$(LC_ALL=C pacman -Si -- "$name" 2>/dev/null); then
        in_host="$(field Repository "$repo_info") $(field Version "$repo_info")"
        note "host repos   : $in_host — $(field Description "$repo_info")"
    fi
    variants=$(LC_ALL=C pacman -Ssq -- "^${esc}(-[A-Za-z0-9@._+]+)?$" 2>/dev/null | grep -vx -- "$name" | sort -u | paste -sd' ' -)
    [[ -n $variants ]] && note "host variants: $variants"
    if inst_info=$(LC_ALL=C pacman -Qi -- "$name" 2>/dev/null); then
        note "installed   : $(field Version "$inst_info")"
    fi

    # --- AUR --------------------------------------------------------------------------------------------
    if info_json=$(fetch "$AUR_RPC/info" --data-urlencode "arg[]=$name"); then
        while IFS=$'\t' read -r n v m state votes; do
            [[ -n $n ]] || continue
            note "AUR          : $n $v — $m, $state, $votes votes"
            if [[ $m == orphan ]]; then who='ORPHAN — can be adopted'; else who="maintained by $m"; fi
            in_aur+="$v ($state, $who); "
        done < <(aur_rows "$info_json" '.Name == $name')
    else
        note "AUR          : lookup failed (network or rate limit) — check https://aur.archlinux.org/packages?K=$name"
    fi
    if search_json=$(fetch "$AUR_RPC/search/$name" --data-urlencode "by=name"); then
        aur_variants=$(aur_rows "$search_json" '.Name == $name or (.Name | startswith($name + "-"))' |
            awk -F'\t' -v n="$name" '$1 != n {print $1" ("$3")"}' | paste -sd' ' -)
        [[ -n $aur_variants ]] && note "AUR variants : $aur_variants"
    fi
    if prov_json=$(fetch "$AUR_RPC/search/$name" --data-urlencode "by=provides"); then
        providers=$(aur_rows "$prov_json" '(.Provides // []) | index($name) != null' | cut -f1 | paste -sd' ' -)
        [[ -n $providers ]] && note "provided by  : $providers"
    fi

    # --- verdict (priority: Arch repos > AUR > host-only > free) ------------------------------------------
    if [[ -n $in_arch ]]; then
        verdict="TAKEN — in the Arch Linux official repositories (${in_arch%; }). The AUR must not contain it; a variant needs another name plus conflicts=('$name')."
    elif [[ -n $in_aur ]]; then
        verdict="TAKEN — in the AUR (${in_aur%; }). Update, adopt or comment on it instead of creating a duplicate."
    elif [[ -n $in_host ]]; then
        verdict="NAME FREE for the AUR — only present in this host's repositories ($in_host; ${host_id:-host} package, not in Arch)."
    else
        verdict="FREE — not in the Arch repositories and not in the AUR."
    fi
    printf '%s: %s\n' "$name" "$verdict"
done
