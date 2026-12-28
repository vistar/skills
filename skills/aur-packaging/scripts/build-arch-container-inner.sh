#!/usr/bin/env bash
# build-arch-container-inner.sh — root part of build-arch-container.sh, executed inside the Arch container.
# Not meant to be run by hand; see build-arch-container.sh for the documented interface.
#
# Environment: KEYS (newline-separated fingerprints, may be empty), KEYSERVER, VERBOSE (0/1).
# Arguments: passed verbatim to makepkg. The package directory is mounted at /work.
set -euo pipefail

uid=$(stat -c %u /work); gid=$(stat -c %g /work)
if (( uid == 0 )); then
    echo "error: the package directory is owned by root; build as a regular user" >&2
    exit 2
fi

# Refresh the databases together with the keyring (a fresh image has no databases yet), then a full
# upgrade so the package set matches the mirrors.
if (( ${VERBOSE:-0} )); then
    pacman -Sy --noconfirm archlinux-keyring && pacman -Su --noconfirm
else
    pacman -Sy --noconfirm archlinux-keyring >/dev/null && pacman -Su --noconfirm >/dev/null
fi

getent group "$gid" >/dev/null || groupadd -g "$gid" builder
getent passwd "$uid" >/dev/null || useradd -m -u "$uid" -g "$gid" -s /bin/bash builder
user=$(getent passwd "$uid" | cut -d: -f1)
printf '%s ALL=(ALL) NOPASSWD: ALL\n' "$user" > /etc/sudoers.d/aur-builder
chmod 440 /etc/sudoers.d/aur-builder

if [[ -n ${KEYS:-} ]]; then
    while read -r fpr; do
        [[ -n $fpr ]] || continue
        # runuser execs the command directly: no shell string is built from any value
        if ! runuser -u "$user" -- gpg --batch --keyserver "$KEYSERVER" --recv-keys "$fpr" >/dev/null 2>&1; then
            echo "error: could not import PGP key $fpr from $KEYSERVER" >&2
            exit 2
        fi
    done <<< "$KEYS"
fi

# "$@" carries the makepkg arguments unchanged.
cd /work
exec runuser -u "$user" -- makepkg "$@"
