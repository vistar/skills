#!/usr/bin/env bash
# build-arch-container.sh — build a PKGBUILD inside a disposable Arch Linux container.
#
# Usage: build-arch-container.sh [-i IMAGE] [-k FPR]... [-s KEYSERVER] [-v] [-- <makepkg args>]
#
#   run it from (or point it at) the directory that holds the PKGBUILD
#   -i, --image IMAGE      image to build once and reuse (default: aur-builder, FROM archlinux:base-devel)
#   -k, --key FPR          import a PGP key into the container user's keyring (repeatable); default:
#                          every fingerprint listed in validpgpkeys of the PKGBUILD
#   -s, --keyserver URL    keyserver used for the import (default: hkps://keyserver.ubuntu.com)
#   -v, --verbose          show the container's package database refresh
#       -- <args>          makepkg arguments (default: -s --noconfirm -f); e.g. -- -s --nocheck
#
# Why: the AUR targets Arch Linux. On Manjaro (no devtools) or any other host this gives a build with
# only the declared dependencies installed, against current Arch repositories — the closest local
# equivalent of `pkgctl build`. The container is thrown away afterwards; only files written into the
# package directory (sources, src/, pkg/, *.pkg.tar.zst) stay on the host, owned by the invoking user.
# Never run it on a PKGBUILD you have not read: build functions execute inside the container.
# Requires: docker, a running docker daemon, network access.
#
# Exit status: makepkg's exit status; 2 on usage or environment errors.
set -euo pipefail

image=aur-builder keys=() keyserver=hkps://keyserver.ubuntu.com verbose=0 dir=.
makepkg_args=(-s --noconfirm -f)
while (( $# )); do
    case $1 in
        -i|--image)     image=$2; shift 2 ;;
        -k|--key)       keys+=("$2"); shift 2 ;;
        -s|--keyserver) keyserver=$2; shift 2 ;;
        -v|--verbose)   verbose=1; shift ;;
        -h|--help)      sed -n '2,/^set -/p' "${BASH_SOURCE[0]}" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;;
        --)             shift; if (( $# )); then makepkg_args=("$@"); fi; shift $# ;;
        -*)             printf 'error: unknown option: %s\n' "$1" >&2; exit 2 ;;
        *)              dir=$1; shift ;;
    esac
done
die() { printf 'error: %s\n' "$*" >&2; exit 2; }

[[ -d $dir ]] || die "not a directory: $dir"
pkgdir=$(cd "$dir" && pwd) || die "cannot enter $dir"
[[ -f $pkgdir/PKGBUILD ]] || die "no PKGBUILD in $pkgdir"
[[ $keyserver =~ ^hkps://[A-Za-z0-9.-]+$ ]] || die "keyserver must look like hkps://host.example"
for k in "${keys[@]}"; do
    [[ $k =~ ^[0-9A-Fa-f]{40}$ ]] || die "not a PGP fingerprint: $k"
    keys=("${k^^}")
done
command -v docker >/dev/null 2>&1 || die "docker is not installed"
docker info >/dev/null 2>&1 || die "the docker daemon is not reachable"
(( EUID != 0 )) || die "run as the regular user who owns the package directory"
inner=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/build-arch-container-inner.sh
[[ -f $inner ]] || die "missing companion script: $inner"

# Default: trust exactly the keys the PKGBUILD names in validpgpkeys.
if (( ${#keys[@]} == 0 )); then
    while read -r fpr; do
        [[ -n $fpr ]] && keys+=("$fpr")
    done < <(grep -oE '\b[0-9A-F]{40}\b' "$pkgdir/PKGBUILD" || true)
fi

# One-time image: Arch base-devel with an initialised pacman keyring.
if ! docker image inspect "$image" >/dev/null 2>&1; then
    printf '>> building image %s (one-time, ~300 MB download, ~1 GB on disk)\n' "$image" >&2
    docker build -q -t "$image" - <<'EOF'
FROM archlinux:base-devel
RUN pacman-key --init && pacman-key --populate archlinux
EOF
fi

# The companion script runs as root first (user, sudo, database refresh), then as an unprivileged user
# with the same uid/gid as the package directory's owner, so files created in the bind mount belong
# to the invoking user on the host. Data travels through environment variables and positional
# parameters only — nothing is interpolated into a shell command.
printf '>> building %s in %s (archlinux container, makepkg %s)\n' "$(basename "$pkgdir")" "$pkgdir" "${makepkg_args[*]}" >&2
docker run --rm \
    -v "$pkgdir:/work" -v "$inner:/aur-inner.sh:ro" -w /work \
    -e VERBOSE="$verbose" -e KEYS="$(printf '%s\n' "${keys[@]}")" -e KEYSERVER="$keyserver" \
    "$image" bash /aur-inner.sh "${makepkg_args[@]}"
