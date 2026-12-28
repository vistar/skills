# Working on Manjaro — local differences

Verified on the target host (Manjaro, pacman 7.1, KDE Plasma) 2026-12-24. Everything in the other references
applies unchanged except where noted here.

## Available / missing tools

| Tool | Status | Consequence |
|---|---|---|
| `makepkg`, `updpkgsums` (pacman-contrib), `namcap`, `arch-meson`, `docker` (running), `yay`, `paru`, `git-lfs`, `jq` | available | the whole workflow works locally |
| `devtools` (`pkgctl`, `extra-x86_64-build`, `find-libdeps`, `find-libprovides`, `makerepropkg`), `checksec`, `shellcheck` | **not in Manjaro repos** | use `scripts/build-arch-container.sh` for clean-room Arch builds; skip `pkgctl license check`; `checksec`/`shellcheck` steps in `scripts/check-pkgbuild.sh` degrade to optional warnings |
| `bsdtar` | may be absent | `check-pkgbuild.sh` falls back to GNU `tar --zstd` automatically |
| rust toolchain via **rustup** (not the `rust` package) | host-specific | `export RUSTUP_TOOLCHAIN=stable` in Rust PKGBUILDs is not optional here — without it cargo uses the rustup default, which may differ ([rust.md](rust.md)) |

## Clean builds against Arch repositories

`scripts/build-arch-container.sh <dir>` builds the PKGBUILD inside a disposable
`archlinux:base-devel` container (only declared deps installed, current Arch databases, PGP keys from
`validpgpkeys` imported automatically, uid-mapped so outputs are owned by you). One-time image
`aur-builder` ≈ 1 GB; a trivial build takes ~35 s, a full toolchain-heavy build depends on deps.

Use it when: the host is Manjaro (always true here), dependencies would pollute the host, or you want the
Arch-only package set. `makepkg -s` locally is fine for quick iterations of `any`-arch packages.

## Host quirks to remember

- `MAKEFLAGS="-j2"` in `/etc/makepkg.conf`; 28 cores available — pass `MAKEFLAGS="-j$(nproc)"` per command
  (`MAKEFLAGS=-j16 makepkg -s`) when a build is slow. Never put `-j` into the PKGBUILD.
- `~/.gnupg/gpg.conf` has been misconfigured before (dead `pool.sks-keyservers.net`); the working keyserver is
  `hkps://keyserver.ubuntu.com`. If `gpg --recv-keys <fpr>` fails for `validpgpkeys`, check that file first
  (fixed 2026-11-08, may regress through KGpg).
- No AUR SSH write access is configured (`~/.ssh/config` has no `aur.archlinux.org` entry). Publishing requires
  a dedicated key (`ssh-keygen -f ~/.ssh/aur`) + adding the public key to the AUR account + the ssh config
  block from [aur-submission.md](aur-submission.md). Read-only cloning (`https://aur.archlinux.org/<pkg>.git`,
  `yay -G`, `paru -G`) works without it.
- `namcap` runs the system Python — safe to run on any PKGBUILD.

## Publishing gate

Never push to the AUR (or otherwise publish) without an explicit user confirmation in that session; prepare
everything (PKGBUILD, .SRCINFO, commit message) and let the user run `git push` or confirm it.
