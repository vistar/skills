#!/usr/bin/env bash
# check-pkgbuild.sh — lint a PKGBUILD, its .SRCINFO and (optionally) the built package.
#
# Usage: check-pkgbuild.sh [-p FILE]... [-n] [-q] [DIR]
#   DIR                 directory containing the PKGBUILD (default: current directory)
#   -p, --package FILE  built package to inspect as well (repeatable);
#                       default: every *.pkg.tar.* found in DIR
#   -n, --no-package    do not inspect package files
#   -q, --quiet         print problems and the summary only
#   -h, --help
#
# Exit status: 0 = no errors (warnings allowed), 1 = errors, 2 = cannot run.
# Read-only: nothing is built, installed or downloaded. The PKGBUILD is *sourced* (top level only,
# exactly like makepkg does), so run it only on PKGBUILDs you have already read.
# namcap and shellcheck are used when installed.
set -uo pipefail

err()  { printf 'E  %s\n' "$*"; errors+=("$*"); }
warn() { printf 'W  %s\n' "$*"; warnings+=("$*"); }
info() { (( quiet )) || printf 'i  %s\n' "$*"; }
die()  { printf 'error: %s\n' "$*" >&2; exit 2; }
have() { command -v "$1" >/dev/null 2>&1; }
usage() { sed -n '2,/^set -/p' "${BASH_SOURCE[0]}" | sed '$d' | sed 's/^# \{0,1\}//'; }
# pkg_tar ARGS… — read a package tarball (bsdtar when available, otherwise GNU tar with the right
# decompressor; Arch packages are .pkg.tar.zst today)
pkg_tar() {
    if have bsdtar; then bsdtar "$@"
    else tar --zstd "$@"; fi
}

errors=() warnings=() packages=() quiet=0 inspect_pkgs=1 dir=.
while (( $# )); do
    case $1 in
        -p|--package)   packages+=("$2"); shift 2 ;;
        -n|--no-package) inspect_pkgs=0; shift ;;
        -q|--quiet)     quiet=1; shift ;;
        -h|--help)      usage; exit 0 ;;
        --)             shift; break ;;
        -*)             die "unknown option: $1 (see --help)" ;;
        *)              dir=$1; shift ;;
    esac
done
[[ -d $dir ]] || die "not a directory: $dir"
cd "$dir" || die "cannot enter $dir"
[[ -f PKGBUILD ]] || die "no PKGBUILD in $dir"

tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

finish() {
    printf '\n%s: %d error(s), %d warning(s)\n' "$dir" "${#errors[@]}" "${#warnings[@]}"
    (( ${#errors[@]} == 0 ))
}

# --- 1. syntax ---------------------------------------------------------------------------------------------
if ! bash -n PKGBUILD 2>"$tmp/syntax"; then
    err "bash syntax error: $(tr '\n' ' ' < "$tmp/syntax")"
    finish; exit $?
fi

# --- 2. load top-level variables and functions (in a subshell, like makepkg does) ----------------------------
load_rc=0
(
    export CARCH="$(uname -m)"
    before_vars= before_funcs=                       # pre-declare so they are in the "before" lists
    before_vars=$(compgen -v | sort); before_funcs=$(declare -F | awk '{print $3}' | sort)
    # shellcheck disable=SC1091
    source ./PKGBUILD >/dev/null 2>"$tmp/source.err" || exit 1
    comm -13 <(printf '%s\n' "$before_vars") <(compgen -v | sort) > "$tmp/new_vars"
    comm -13 <(printf '%s\n' "$before_funcs") <(declare -F | awk '{print $3}' | sort) > "$tmp/new_funcs"
    while read -r v; do [[ -n $v ]] && declare -p "$v"; done < "$tmp/new_vars"
) > "$tmp/vars.sh" || load_rc=$?

if (( load_rc )); then
    err "PKGBUILD cannot be parsed: $(tail -n 3 "$tmp/source.err" | tr '\n' ' ')"
    finish; exit $?
fi
# shellcheck disable=SC1090
source "$tmp/vars.sh"
mapfile -t new_vars < "$tmp/new_vars"
mapfile -t new_funcs < "$tmp/new_funcs"

# is_declared NAME: true when the PKGBUILD assigns the variable (an empty array is "declared" but not "-v")
is_declared() { declare -p "$1" >/dev/null 2>&1; }
# is_empty NAME: true when the variable is unset, an empty string or an empty array
is_empty() {
    local -n ref=$1
    local decl
    is_declared "$1" || return 0
    decl=$(declare -p "$1" 2>/dev/null)
    case $decl in
        "declare -a"*|"declare -A"*) (( ${#ref[@]} == 0 )) ;;
        *) [[ -z $ref ]] ;;
    esac
}
# values NAME: print all elements of a string-or-array variable; status 1 when unset or empty
values() {
    local -n ref=$1
    is_empty "$1" && return 1
    printf '%s\n' "${ref[@]}"
}

# --- 3. mandatory fields ------------------------------------------------------------------------------------
for v in pkgname pkgver pkgrel arch; do
    values "$v" >/dev/null || err "mandatory field '$v' is missing or empty"
done
mapfile -t pkgname_list < <(values pkgname)
mapfile -t arch_list < <(values arch)
for n in "${pkgname_list[@]}"; do
    [[ $n =~ ^[a-z0-9@._+][a-z0-9@._+-]*$ ]] || err "invalid package name '$n' (lowercase; a-z 0-9 @ . _ + -; no leading . or -)"
done
if [[ -v pkgver ]]; then
    [[ $pkgver =~ ^[A-Za-z0-9._]+$ ]] || { [[ $pkgver =~ [-:/[:space:]] ]] && err "pkgver='$pkgver' contains a forbidden character (no hyphens: use _)" || warn "pkgver='$pkgver' has unusual characters (letters, digits and periods only)"; }
fi
if [[ -v pkgrel ]]; then
    [[ $pkgrel =~ ^[1-9][0-9]*(\.[0-9]+)?$ ]] || err "pkgrel='$pkgrel' must be a positive integer"
fi
if (( ${#arch_list[@]} )); then
    for a in "${arch_list[@]}"; do [[ $a =~ ^[a-z0-9_]+$ ]] || err "invalid arch entry '$a'"; done
    if [[ ${arch_list[*]} == *any* && ${#arch_list[@]} -gt 1 ]]; then err "arch=('any') cannot be combined with other architectures"; fi
    [[ ${arch_list[*]} == *x86_64* || ${arch_list[*]} == *any* ]] || warn "arch does not include x86_64 — the AUR will not accept the package"
fi
if values license >/dev/null; then
    while read -r l; do
        [[ $l =~ ^custom:.+ ]] && continue
        [[ $l =~ ^custom$ ]] && { err "license 'custom' without a file name — use 'custom:<name>' and install /usr/share/licenses/$pkgname/<name>"; continue; }
        [[ $l =~ ^(GPL|GPL2|GPL3|LGPL|LGPL2|LGPL2\.1|LGPL3|AGPL|AGPL3|BSD|FDL|APACHE|Apache|Python|PerlArtistic|unknown)$ ]] && warn "license '$l' is not an SPDX identifier — use e.g. GPL-2.0-or-later, LGPL-2.1-only, MIT, BSD-2-Clause, Apache-2.0, ISC"
    done < <(values license)
else
    err "license is missing — put the upstream license (SPDX) or ('custom:name')"
fi
if [[ -v pkgdesc ]]; then
    (( ${#pkgdesc} > 80 )) && warn "pkgdesc is ${#pkgdesc} characters long (keep it ≲80)"
    for n in "${pkgname_list[@]}"; do
        [[ -n $n && ${pkgdesc,,} == *"${n,,}"* ]] && { warn "pkgdesc repeats the package name"; break; }
    done
fi
if [[ -v url ]]; then
    [[ $url == https://* ]] || warn "url should start with https:// (got '$url')"
fi

# --- 4. etiquette: custom names, empty arrays, sudo, /usr/local, line length ---------------------------------
known_vars=' pkgname pkgbase pkgver pkgrel epoch pkgdesc arch url license groups depends makedepends checkdepends optdepends provides conflicts replaces backup options install changelog source noextract validpgpkeys xdata cksums md5sums sha1sums sha224sums sha256sums sha384sums sha512sums b2sums '
arch_suffix_re='_(any|x86_64|i[3-7]86|aarch64|armv[67]h|arm|riscv64|loongarch64|pentium4)$'
is_known_var() {
    local full=$1 v
    [[ $full == _* ]] && return 0
    [[ $known_vars == *" $full "* ]] && return 0
    # architecture-specific variant such as source_x86_64 or sha256sums_armv7h
    [[ $full =~ $arch_suffix_re ]] || return 1
    v=${full%_"${BASH_REMATCH[1]}"}
    [[ $known_vars == *" $v "* ]]
}
for v in "${new_vars[@]}"; do
    is_known_var "$v" || warn "custom top-level variable '$v' — prefix it with an underscore (… conflict with makepkg internals)"
done
for f in "${new_funcs[@]}"; do
    [[ $f =~ ^(_.*|prepare|build|check|package|pkgver|verify|package_.+)$ ]] || warn "custom top-level function '$f' — prefix its name with an underscore"
done
for v in epoch groups depends makedepends checkdepends optdepends provides conflicts replaces backup options noextract validpgpkeys xdata install changelog; do
    is_declared "$v" && is_empty "$v" && warn "empty '$v=' — remove the line"
done
for n in "${pkgname_list[@]}"; do
    values provides 2>/dev/null | grep -qx -- "$n" && warn "provides lists the package's own name '$n' (implicit)"
    values conflicts 2>/dev/null | grep -qx -- "${n%%=*}" && warn "conflicts lists the package's own name '$n'"
done
if values options >/dev/null; then
    while read -r o; do
        o=${o#!}
        [[ $o =~ ^(strip|docs|libtool|staticlibs|emptydirs|zipman|ccache|distcc|buildflags|makeflags|debug|lto)$ ]] || { [[ $o == autodeps ]] && warn "options=(autodeps): makepkg adds library deps at build time only — .SRCINFO would lack them; list depends/provides explicitly" || warn "unknown options entry '$o'"; }
    done < <(values options)
fi
if ! have gpg && values validpgpkeys >/dev/null; then warn "validpgpkeys set but gpg is not installed — PGP verification will fail"; fi
if values validpgpkeys >/dev/null; then
    while read -r k; do [[ $k =~ ^[0-9A-F]{40}$ ]] || err "validpgpkeys entry '$k' is not a full uppercase fingerprint (40 hex digits, no spaces)"; done < <(values validpgpkeys)
fi
if [[ -v install && -n $install ]]; then [[ -f $install ]] || err "install script '$install' not found next to the PKGBUILD"; fi
if [[ -v changelog && -n $changelog ]]; then [[ -f $changelog ]] || err "changelog '$changelog' not found"; fi

while read -r ln; do err "line $ln uses sudo — PKGBUILD functions must never call sudo (dependencies go to depends/makedepends)"; done < <(awk '/^[[:space:]]*#/ {next} /(^|[^a-zA-Z_])sudo[[:space:]]/ {print FNR}' PKGBUILD)
readonly prefix_re='(--prefix|PREFIX)[[:space:]]*[=:]?[[:space:]]*"?/usr/local'
while read -r ln; do err "line $ln installs to /usr/local — Arch packages install to /usr"; done < <(awk -v re="$prefix_re" '/^[[:space:]]*#/ {next} $0 ~ re {print FNR}' PKGBUILD)
while read -r ln; do warn "line $ln mentions /usr/local — make sure nothing is installed there"; done < <(awk -v re="$prefix_re" '/^[[:space:]]*#/ {next} /\/usr\/local/ && $0 !~ re {print FNR}' PKGBUILD)
long=$(awk 'length > 100 {print FNR}' PKGBUILD | paste -sd, -)
[[ -n $long ]] && warn "lines longer than 100 characters: $long"
grep -Eq '^[[:space:]]*# Maintainer:' <(head -n 5 PKGBUILD) || warn "no '# Maintainer: Name <address at domain dot tld>' header at the top (required for AUR submissions)"

# --- 5. sources and checksums ------------------------------------------------------------------------------
sum_vars=()
for s in sha256sums b2sums sha512sums sha384sums sha224sums sha1sums md5sums cksums; do
    values "$s" >/dev/null && sum_vars+=("$s")
done
vcs_suffix_re='-git|-svn|-hg|-bzr|-darcs|-cvs$'
# expected checksum length per array type (0 = don't check length)
sum_len() {
    case $1 in
        cksums) echo 0 ;; md5sums) echo 32 ;; sha1sums) echo 40 ;;
        sha224sums) echo 56 ;; sha256sums) echo 64 ;; sha384sums) echo 96 ;;
        sha512sums) echo 128 ;; b2sums) echo 128 ;; *) echo 0 ;;
    esac
}
# looks_like_placeholder SUM — catches template leftovers before they reach makepkg
looks_like_placeholder() {
    local s=$1
    [[ $s =~ ^0+$ ]] && return 0                       # all zeros
    [[ ${s,,} == *deadbeef* ]] && return 0             # tutorial placeholder
    [[ $s =~ ^(.)\1+$ ]] && return 0                   # one repeated character
    return 1
}
check_source_pair() {   # $1 = source array name, $2 = checksum array name ('' when absent)
    local -n src=$1
    [[ -n $2 ]] && local -n sums=$2
    local n=${#src[@]} entry url i=0 has_vcs_tip=0 has_sig=0
    (( n )) || return
    [[ -n $2 ]] || { err "source array '${1}' has $n entries but no checksum array was found"; return; }
    (( ${#sums[@]} != n )) && err "'$1' has $n entries but '$2' has ${#sums[@]} — regenerate with updpkgsums"
    for entry in "${src[@]}"; do
        url=${entry#*::}; [[ $entry == *::* ]] || url=$entry
        local kind=file
        [[ $url =~ ^(git|hg|svn|bzr|fossil)\+ ]] && kind=vcs
        [[ $url == *://* ]] && [[ $kind == file ]] && kind=url
        local sum='?'; (( i < ${#sums[@]} )) && sum=${sums[$i]}; i=$((i + 1))
        if [[ $sum != SKIP && $sum != '?' ]]; then
            local want; want=$(sum_len "$2")
            (( want )) && (( ${#sum} != want )) && err "$2: checksum has ${#sum} characters, $want expected for this type ('${entry}')"
            looks_like_placeholder "$sum" && warn "$2: checksum '$sum' looks like a placeholder — replace it with the real one (updpkgsums) before publishing"
        fi
        case $kind in
            file) [[ -f $url ]] || err "$1: local source file '$url' does not exist" ;;
            url)
                [[ $url == http://* ]] && warn "$1: insecure http:// source '$url'"
                [[ $url == git://* || $url == *://git@* ]] && warn "$1: non-https git source '$url' — use git+https://"
                [[ $url == *sourceforge.net* && $url != https://downloads.sourceforge.net/* ]] && warn "$1: SourceForge mirror URL '$url' — use https://downloads.sourceforge.net"
                [[ $url == */releases/latest/* ]] && err "$1: unpinned 'latest release' URL '$url' — use a URL containing \$pkgver"
                ;;
            vcs)
                [[ $url == *'#tag='* || $url == *'#commit='* || $url == *'#revision='* ]] || has_vcs_tip=1
                ;;
        esac
        [[ $entry =~ \.(sig|sign|asc)$ ]] && has_sig=1
        if [[ $sum == SKIP ]]; then
            if [[ $kind == vcs && $url != *'#tag='* && $url != *'#commit='* && $url != *'#revision='* ]] || [[ $entry =~ \.(sig|sign|asc)$ ]]; then
                info "$1: SKIP accepted for '$entry'"
            else
                err "$1: checksum 'SKIP' for the static source '$entry' — put the real checksum"
            fi
        fi
    done
    (( has_vcs_tip )) && { [[ ${pkgname_list[*]} =~ $vcs_suffix_re ]] || err "VCS tip source without a -git/-svn/-hg/-bzr suffix in pkgname ('${pkgname_list[*]}')"; }
    (( has_sig )) && { values validpgpkeys >/dev/null || warn "$1: signature files present but validpgpkeys is empty — makepkg will trust any key in your keyring; pin the signer's fingerprint"; }
}
check_source_pair source "${sum_vars[0]:-}"
(( ${#sum_vars[@]} > 1 )) && warn "several checksum arrays present (${sum_vars[*]}) — keep one (sha256sums or b2sums)"
[[ ${sum_vars[0]:-} =~ ^(md5sums|sha1sums|cksums)$ ]] && warn "weak checksum type '${sum_vars[0]}' — use sha256sums or b2sums"
if values source >/dev/null && (( ${#sum_vars[@]} == 0 )); then err "no checksum array found — add sha256sums=() (updpkgsums)"; fi
if values validpgpkeys >/dev/null && ! values source | grep -Eq '\.(sig|sign|asc)$|\?signed'; then warn "validpgpkeys set but no signature source (*.sig/*.asc or ?signed) to verify"; fi
for v in "${new_vars[@]}"; do
    [[ $v =~ ^source_(.+)$ ]] || continue
    a=${BASH_REMATCH[1]}
    pair=""
    for s in "${sum_vars[@]}"; do [[ -v ${s}_$a ]] && pair=${s}_$a; done
    check_source_pair "$v" "$pair"
done

# --- 6. .SRCINFO --------------------------------------------------------------------------------------------
if [[ ! -f .SRCINFO ]]; then
    err ".SRCINFO is missing — create it with: makepkg --printsrcinfo > .SRCINFO"
elif makepkg --printsrcinfo > "$tmp/srcinfo.new" 2>"$tmp/srcinfo.err"; then
    if ! diff -u .SRCINFO "$tmp/srcinfo.new" > "$tmp/srcinfo.diff"; then
        err ".SRCINFO is out of date — run: makepkg --printsrcinfo > .SRCINFO"
        info "difference (yours vs generated):"
        (( quiet )) || sed 's/^/     /' "$tmp/srcinfo.diff" | head -n 24
    fi
else
    err "makepkg --printsrcinfo failed: $(tail -n 2 "$tmp/srcinfo.err" | tr '\n' ' ')"
fi

# --- 7. external linters --------------------------------------------------------------------------------------
# namcap_line PREFIX LINE — classify one namcap message. Two shapes occur:
#   "PKGBUILD (W): text"          (PKGBUILD lint)   and
#   "pkgname E: text"             (package lint, no parenthesis suffix)
readonly _namcap_re='(^|[) ])([EW]):[[:space:]]+(.*)$'
namcap_line() {
    local line=$2
    if [[ $line =~ $_namcap_re ]]; then
        if [[ ${BASH_REMATCH[2]} == E ]]; then
            err "namcap$1: ${BASH_REMATCH[3]}"
        else
            warn "namcap$1: ${BASH_REMATCH[3]}"
        fi
    else
        info "namcap$1: $line"
    fi
}
if have namcap; then
    out=$(namcap PKGBUILD 2>&1) || true
    while read -r line; do
        [[ -n $line ]] && namcap_line "" "$line"
    done <<< "$out"
else
    info "namcap is not installed — install it (pacman -S namcap) for dependency and permission analysis"
fi
if have shellcheck; then
    out=$(shellcheck --norc -s bash -e SC2034,SC2148,SC2154,SC2164,SC1090,SC1091,SC2155 -f gcc PKGBUILD 2>&1) || true
    while read -r line; do
        [[ $line == PKGBUILD:* ]] && warn "shellcheck: ${line#PKGBUILD:}"
    done <<< "$out"
fi

# --- 8. built package(s) --------------------------------------------------------------------------------------
if (( inspect_pkgs )); then
    (( ${#packages[@]} )) || while IFS= read -r f; do packages+=("$f"); done < <(ls -1 -- *.pkg.tar.* 2>/dev/null)
fi
for pkg in "${packages[@]}"; do
    [[ -f $pkg ]] || { err "package file not found: $pkg"; continue; }
    info "inspecting $pkg"
    pkg_tar -tf "$pkg" > "$tmp/list" 2>/dev/null || { err "cannot list $pkg"; continue; }
    while read -r p; do err "package contains forbidden path '/$p'"; done < <(awk '!/^\.$/ {sub(/^\.\//, ""); print}' "$tmp/list" | grep -E '^(bin|sbin|dev|home|srv|media|mnt|proc|root|selinux|sys|tmp|var/tmp|run)(/|$)')
    grep -Eq '^(\./)?usr/local(/|$)' "$tmp/list" && err "package installs files under /usr/local"
    if [[ -v provides ]]; then
        while read -r lib; do
            soname=${lib##*/}; soname=${soname%%.so.*}.so
            values provides | grep -qx -- "$soname" || warn "shared library '$soname' is shipped but not listed in provides"
        done < <(grep -E '^(\./)?usr/lib/[^/]+\.so(\.[0-9]+)+$' "$tmp/list")
    fi
    pkg_tar -tvf "$pkg" 2>/dev/null | awk '
        { mode = $1 }
        mode !~ /^-/ { next }                          # regular files only (symlinks show as lrwxrwxrwx)
        { sub(/^([^ ]+ +){8}/, ""); path = $0 }
        substr(mode, 9, 1) == "w" { print "W\t" path; next }
        substr(mode, 4, 1) == "s" || substr(mode, 7, 1) == "s" { print "S\t" path }
    ' > "$tmp/perms"
    while IFS=$'\t' read -r kind p; do
        [[ -n $p ]] || continue
        if [[ $kind == W ]]; then err "world-writable file: $p"; else warn "setuid/setgid file: $p"; fi
    done < "$tmp/perms"
    pkg_tar -xOf "$pkg" .PKGINFO 2>/dev/null | awk -F' = ' '/^pkg(ver|rel) = / {print $1" = "$2}' > "$tmp/meta"
    # .PKGINFO stores pkgver as the full "pkgver-pkgrel" (with "epoch:" prefix when epoch > 0)
    fullver="$pkgver-$pkgrel"
    if [[ -n ${epoch:-} && $epoch != 0 ]]; then fullver="$epoch:$fullver"; fi
    grep -qx -- "pkgver = $fullver" "$tmp/meta" ||
        warn "$pkg was built from an older PKGBUILD (pkgver = $fullver expected) — rebuild before publishing"
    if have namcap; then
        out=$(namcap "$pkg" 2>&1) || true
        while read -r line; do
            [[ -n $line ]] && namcap_line " $pkg" "$line"
        done <<< "$out"
    fi
    if have checksec; then
        info "checksec on the package binaries:"
        rm -rf "$tmp/x"; mkdir -p "$tmp/x"; pkg_tar -xf "$pkg" -C "$tmp/x" 2>/dev/null
        find "$tmp/x" -type f -exec file {} + | awk -F: '/ELF/ {print $1}' | while read -r elf; do checksec --file="$elf"; done
    fi
done

finish
