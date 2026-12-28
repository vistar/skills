---
name: aur-packaging
description: Create, review, build and publish Arch Linux / AUR packages (PKGBUILDs) per the official Arch package guidelines. Use whenever the user wants to package software for Arch or Manjaro, write/fix/audit a PKGBUILD, generate .SRCINFO, submit or adopt a package in the AUR, or package a Python, Rust, Go, Node.js, KDE/Plasma, GNOME, Java, Haskell, font, web app, DKMS/kernel module, Wine/Windows program or any other software type — even when they never say "PKGBUILD" or "AUR".
---

# AUR / Arch packaging

Authoritative knowledge base for packaging software for Arch Linux and the AUR, built from the official Arch
Developer Manual ([package guidelines](https://manual.archlinux.page/package-guidelines/), all 31 pages),
[AUR submission guidelines](https://wiki.archlinux.org/title/AUR_submission_guidelines), and the local
`PKGBUILD(5)`/`makepkg(8)` man pages (pacman 7.1). Reviewed 2026-12-24. Guidance copied from the manual is
verbatim; additions (verified against official PKGBUILDs, a Plasma 6 system, or the local Manjaro host) are
marked "supplement".

## Non-negotiables

Never violate these, whatever the build error says (details in
[references/general-guidelines.md](references/general-guidelines.md)):

- Never install to `/usr/local`, never leave `/usr/libexec` paths in the package.
- Never remove checksums or PGP verification, never add `SKIP` to a static source because a release "suddenly
  lacks" it — fix it with upstream instead.
- Never weaken the default build flags (drop `-O2`, `_FORTIFY_SOURCE`, PIE, RELRO) to make a build pass.
- Never `sudo` inside a PKGBUILD function; never download anything outside `source=()` at build time.
- Never publish (push to AUR) without the user's explicit confirmation in this session.
- A package already in the official Arch repos must not be submitted to the AUR under the same name — check
  first (`scripts/aur-lookup.sh <name>`).

## Workflow

Work in this order; each step points to its reference.

### 0. Identify the package type, read its references first

Before writing a single PKGBUILD line, read the matching type file(s) from the routing table below — they
contain the naming rules, source-URL schemes, dependency mapping and function templates for that type — plus
[references/pkgbuild-reference.md](references/pkgbuild-reference.md) for field/function syntax. Never skip
this: most packaging errors are type-specific (wrong prefix, PyPI URL, `KF6-` prefixed name, …).

### 1. Scope and name check

- Decide the name: base program name vs `python-`/`perl-`/`lib32-` prefix vs `-git`/`-bin`/`-dkms` suffix —
  the rules are in [references/general-guidelines.md](references/general-guidelines.md) and the type file;
  AUR-specific suffix rules in [references/aur-submission.md](references/aur-submission.md).
- Run `scripts/aur-lookup.sh <proposed-name>`: it checks the Arch repositories, this host's repos and the AUR
  (exact name, variants, provides) and prints TAKEN/FREE with the reason. On TAKEN, update/adopt the existing
  package instead of creating a duplicate.
- Confirm with the user before building anything they didn't ask to build.

### 2. Write the PKGBUILD

- Start from `/usr/share/pacman/PKGBUILD.proto` (or `PKGBUILD-vcs.proto` for VCS, `PKGBUILD-split.proto` for
  split packages) and the type file's template.
- Follow the etiquette: `pkgdesc` ≤ 80 chars without the package name, no empty arrays, lines < 100 chars,
  HTTPS sources with real checksums (`updpkgsums`), PGP verification via `validpgpkeys` wherever upstream
  signs, custom top-level variables/functions prefixed `_`.
- `makepkg --printsrcinfo > .SRCINFO` after every metadata change.

### 3. Lint

```bash
scripts/check-pkgbuild.sh <dir>          # + built package files when present
```

Checks syntax, mandatory fields, naming, pkgver/pkgrel/epoch validity, license (SPDX), custom variables,
`sudo`/`/usr/local` usage, source–checksum pairing (`SKIP` abuse, `latest/` URLs, http sources, signature
files without `validpgpkeys`), `.SRCINFO` freshness (diffs against `makepkg --printsrcinfo`), maintainer
header, forbidden paths and permissions inside built packages, version match of built packages — and runs
`namcap` (and `shellcheck` when installed). Fix every `E` before proceeding; judge `W` warnings and either fix
them or explain why they don't apply.

### 4. Build

- Quick iteration of `arch=('any')` packages: `makepkg -s` (add `MAKEFLAGS=-j16` on this 28-core host).
- Everything else on this Manjaro host: `scripts/build-arch-container.sh <dir>` — disposable Arch container,
  only declared dependencies, current Arch databases, imports `validpgpkeys` automatically, outputs owned by
  the invoking user. Why and how: [references/manjaro-notes.md](references/manjaro-notes.md).

### 5. Verify the built package

- Re-run `scripts/check-pkgbuild.sh <dir>` — it now inspects the package file(s): forbidden paths
  (`/bin`, `/run`, `/home`, …), `/usr/local`, world-writable/setuid files, shipped shared libraries missing
  from `provides`, version match.
- `namcap <pkg file>` for missing/redundant dependencies.
- C/C++ binaries: hardening report per [references/security.md](references/security.md) (checksec in the
  container, or `readelf` locally).
- Install-test if the user wants it: `pacman -U <pkg>` (needs sudo — ask), then check the binary runs and
  `pacman -Ql` looks sane.

### 6. Publish (only after user confirmation)

Follow [references/aur-submission.md](references/aur-submission.md): rules of submission, `# Maintainer:`
header, 0BSD `LICENSE`/`REUSE.toml`, the AUR git repository flow, `.SRCINFO` regeneration, commit message,
and what never to commit. The host has no AUR SSH key yet — see
[references/manjaro-notes.md](references/manjaro-notes.md).

## Routing table — which reference to read

Read on demand, not all at once. Multiple matches → read all of them.

| Package / question | Read |
|---|---|
| Any package: fields, naming, deps, sources, licenses, directories | [references/general-guidelines.md](references/general-guidelines.md) |
| PKGBUILD syntax, makepkg flags, .SRCINFO, split packages, .install | [references/pkgbuild-reference.md](references/pkgbuild-reference.md) |
| Submitting/updating to the AUR, `-bin`/`-git` suffix rules, SSH setup, requests | [references/aur-submission.md](references/aur-submission.md) |
| Hardening, checksec, RELRO/PIE/FORTIFY, RPATH, systemd sandboxing | [references/security.md](references/security.md) |
| Python (`python-*`) | [references/python.md](references/python.md) |
| Rust / cargo | [references/rust.md](references/rust.md) |
| Go | [references/go.md](references/go.md) |
| Node.js / npm (`nodejs-*`, Electron caveats) | [references/nodejs.md](references/nodejs.md) |
| KDE / Qt / Plasma (widgets `plasma6-applets-*`, runners, themes, KF6 names) | [references/kde.md](references/kde.md) |
| GNOME / GTK / meson-based desktop apps | [references/gnome.md](references/gnome.md) + [references/meson.md](references/meson.md) |
| CMake projects | [references/cmake.md](references/cmake.md) |
| Meson projects | [references/meson.md](references/meson.md) |
| VCS packages (`-git`), pkgver(), submodules, LFS, pinned tags | [references/vcs.md](references/vcs.md) |
| Java | [references/java.md](references/java.md) |
| Haskell (`haskell-*`, arch-hs) | [references/haskell.md](references/haskell.md) |
| Perl / CPAN (`perl-*`) | [references/perl.md](references/perl.md) |
| PHP libraries (`php-*`) | [references/php.md](references/php.md) |
| Ruby gems (`ruby-*`) | [references/ruby.md](references/ruby.md) |
| R / CRAN / Bioconductor (`r-*`) | [references/r.md](references/r.md) |
| OCaml (`ocaml-*`, dune, findlib) | [references/ocaml.md](references/ocaml.md) |
| Common Lisp | [references/lisp.md](references/lisp.md) |
| .NET / Mono (CLR) | [references/clr.md](references/clr.md) |
| Free Pascal | [references/free-pascal.md](references/free-pascal.md) |
| Fonts (`ttf-`, `otf-`) | [references/font.md](references/font.md) |
| Web applications (users, sysusers/tmpfiles, systemd units) | [references/webapp.md](references/webapp.md) |
| Shells: /etc/shells, completions, zsh/fish functions | [references/shell.md](references/shell.md) |
| DKMS modules (`-dkms`) | [references/dkms.md](references/dkms.md) |
| Prebuilt kernel-module packages | [references/kernel-module.md](references/kernel-module.md) |
| lib32 packages (`lib32-*`) | [references/32-bit.md](references/32-bit.md) |
| MinGW cross-compilation (`mingw-w64-*`) | [references/mingw.md](references/mingw.md) |
| Windows programs under Wine | [references/wine.md](references/wine.md) |
| Non-free software, installer unpacking, DLAGENTS, pkgver auto-bump | [references/non-free.md](references/non-free.md) |
| Eclipse plugins | [references/eclipse-plugins.md](references/eclipse-plugins.md) |
| This host is Manjaro: what works, what's missing, container builds | [references/manjaro-notes.md](references/manjaro-notes.md) |

## Scripts

Run them from the skill directory (base directory of this SKILL.md) or by absolute path:

- `scripts/aur-lookup.sh [-q] NAME…` — is the name free? (Arch repos via archlinux.org JSON API, host
  repos, installed, AUR RPC v5 exact/variants/provides; verdict TAKEN/FREE).
- `scripts/check-pkgbuild.sh [-n] [-q] [DIR]` — full PKGBUILD/.SRCINFO/built-package linter (see step 3).
- `scripts/build-arch-container.sh [-k FPR]… [-v] [DIR] [-- makepkg args]` +
  `scripts/build-arch-container-inner.sh` — clean-room Arch build in Docker (see step 4).
- All three are read-only with respect to the system; `check-pkgbuild.sh` sources the PKGBUILD top level only.
