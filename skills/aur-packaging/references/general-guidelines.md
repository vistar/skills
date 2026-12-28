# General Arch package guidelines

**Source:** [Arch package guidelines](https://manual.archlinux.page/package-guidelines/) — Arch Developer
Manual, reviewed 2026-12-24. These rules apply to *every* package and are deliberately not repeated on the
type-specific pages. AUR submissions additionally follow [aur-submission.md](aur-submission.md). Field-by-field
syntax lives in [pkgbuild-reference.md](pkgbuild-reference.md).

Start from `/usr/share/pacman/PKGBUILD.proto` (also `PKGBUILD-split.proto`, `PKGBUILD-vcs.proto`) and the man
pages `PKGBUILD(5)`, `makepkg(8)`, `makepkg.conf(5)`.

## Etiquette

- **Never install to `/usr/local/`.** Pass the `/usr` prefix explicitly: `--prefix=/usr`,
  `-DCMAKE_INSTALL_PREFIX=/usr`, `--prefix /usr`. Arch packages live under `/usr`; `/usr/local` belongs to the
  local administrator.
- **Do not introduce new variables or functions** unless the package cannot be built without them — they may
  collide with what makepkg itself uses. If one is unavoidable, prefix the name with `_` (`_customvariable=`,
  `_pkgname=`), and declare variables inside functions with `local`.
- **Avoid `/usr/libexec/`.** Put private helpers and modules in `/usr/lib/$pkgname/`
  (e.g. `-DCMAKE_INSTALL_LIBEXECDIR=lib`).
- **Do not call makepkg subroutines** (`error`, `msg`, `msg2`, `plain`, `warning`) — they may change at any
  time. Print with `printf` or `echo`.
- **Echo important messages at install time from an `.install` file** (`install=$pkgname.install`, template in
  `/usr/share/pacman/proto.install`), for example required setup steps. Do not put `optdepends`-style text
  there — pacman prints `optdepends` automatically.
- **Verify dependencies carefully.** They are the most common packaging error. Use `ldd`,
  `ldd --unused --function-relocs`, `readelf -d` on dynamic executables, look at the tools invoked by shipped
  scripts and at upstream docs, and run `namcap` on both the PKGBUILD and the built package. See
  [Dependency auditing](#dependency-auditing-supplement) below.
- **Optional features go to `optdepends`, not `depends`:**

  ```bash
  optdepends=('cups: printing support'
              'sane: scanners support'
              'libgphoto2: digital cameras support'
              'alsa-lib: sound support')
  ```

- **`pkgdesc` must not repeat the package name** ("A text editor for X11", not "Nedit is a text editor for
  X11") and should stay at roughly 80 characters or less.
- **Keep lines below ~100 characters** and remove empty arrays (`provides=()`, `replaces=()` and so on).
- **Keep the conventional field order** shown in the `.proto` files and the PKGBUILD wiki article. It is a
  convention, not a requirement — only correct Bash syntax is mandatory.
- **Quote variables that may contain spaces:** `"$pkgdir"`, `"$srcdir"`.
- **Keep integrity arrays correct.** Regenerate them with `updpkgsums` (pacman-contrib) or `makepkg -g`.
- `packager` metadata is configured through `/etc/makepkg.conf` or the per-user
  `~/.config/pacman/makepkg.conf` / `~/.makepkg.conf` — not in the PKGBUILD.

## Naming

- Allowed characters: alphanumerics plus `@`, `.`, `_`, `+`, `-`. Never start with `-` or `.`. All lowercase.
  Regex: `^[a-z0-9@_+][a-z0-9@._+-]*$`.
- Do **not** suffix the name with the upstream major version (`libfoo`, not `libfoo2`) when the library and its
  users can be expected to keep rolling with new releases. Add the major version only when software cannot
  trivially follow its dependencies (`gtk2`, `gtk3`, `qt5`, `qt6`), or for a frozen legacy branch (`libfoo1`).
- Type-specific prefixes and suffixes (`python-`, `-git`, `-bin`, `lib32-` …) are listed in each
  `references/<type>.md` and in [aur-submission.md](aur-submission.md).

## Versioning

- `pkgver` is **the version released by the author**. Letters are allowed (`2.54BETA32`).
- Only letters, digits and periods. **Hyphens are invalid** — replace with `_`. (Colons, slashes and whitespace
  are invalid too.)
- `pkgrel` is **specific to the distribution**: starts at 1 for a new upstream release, is incremented for every
  PKGBUILD-only change (flags, patches, dependency fixes), and resets to 1 when `pkgver` changes. A sub-release
  such as `1.1` is allowed but rarely needed.
- `epoch` (positive integer, default 0) forces the package to look newer than any lower-epoch version. Use it
  only when upstream changes its versioning scheme so that the new `pkgver` would compare lower than the old
  one (e.g. `20240101` → `3.0`).

## Dependencies

- **Never rely on transitive dependencies** in `depends`, `makedepends` or `checkdepends` — they disappear when
  an intermediate package is updated. List every direct dependency yourself.
- **List all direct shared-library dependencies** as package names (not `libfoo.so` entries). `find-libdeps`
  (devtools, Arch hosts) automates this; alternatives are below.
- Version constraints use `name>=version` and live in `depends`; a package name on its own means "any version".

## Relations

- Do not put `$pkgname` itself in `provides` (always implicitly provided) or in `conflicts` (a package cannot
  conflict with itself).
- **List every shared library the package ships in `provides`** (e.g. `'libsomething.so'` — makepkg appends the
  version automatically). `find-libprovides` (devtools) finds them.
- `replaces` is only honoured by `-Syu` and is "hard" — pacman swaps the old package as soon as it sees the new
  one. In the AUR use it only for genuine renames; for alternative builds of an existing package use
  `conflicts` (+ `provides`).

## Sources

- Prefer **HTTPS**: `https://` for tarballs, `git+https://` for git sources.
- **Verify sources with PGP signatures wherever possible.** If upstream signs tags/commits but not tarballs,
  build from the signed git tag. Put the signer's **full uppercase fingerprint** in `validpgpkeys`; `.sig`,
  `.sign` and `.asc` files listed in `source` are verified automatically (`sha256sums=(... 'SKIP')` for the
  signature file itself).
- When building from a git tag, pin the **tag object hash** instead of the tag name — a force-pushed tag is then
  rejected by git instead of silently changing what gets built:

  ```bash
  _tag=1234567890123456789012345678901234567890 # git rev-parse "v$pkgver"
  source=(git+https://$url.git?signed#tag=$_tag)

  pkgver() {
      cd "$pkgname"
      git describe
  }
  ```

  `#tag=v$pkgver` plus a regular checksum is a simpler, accepted alternative — slightly weaker, because a
  moved tag is only detected after checkout. `pkgver()` guards against bumping `pkgver` without updating `_tag`.
- **Never weaken a package's security or validity** (removing a checksum, dropping PGP verification, adding
  `SKIP`) because an upstream release is broken or unsigned. Stop and ask upstream instead.
- **Source file names must be unique in `$srcdir`** — rename on download when needed:
  `"${pkgname}-${pkgver}.tar.gz::https://${pkgname}.tld/download/${pkgver}.tar.gz"`.
- **Avoid hard-coding mirrors** (SourceForge and similar); they disappear. Use the canonical URL.
- Commits signed with an SSH key can be verified through `gpg.ssh.allowedSignersFile`; see the
  [python-structlog PKGBUILD](https://gitlab.archlinux.org/archlinux/packaging/packages/python-structlog/-/blob/main/PKGBUILD)
  for the pattern.
- All remote fetches must happen through `source` — nothing may be downloaded inside `build()`
  (see [cmake.md](cmake.md) for CMake `FetchContent`, [meson.md](meson.md) for subprojects).

## Working with upstream

- Report build and test problems upstream right away; submit patches upstream rather than carrying them
  forever.
- **Comment every patch and non-obvious workaround in the PKGBUILD with a link to the upstream ticket.** Other
  maintainers must be able to understand why a change exists.
- Track new releases with `nvchecker`, `nvrs` or `urlwatch` instead of polling by hand.

## Directories

| Path | Usage |
|---|---|
| `/etc` | System-essential configuration files |
| `/usr/bin` | Binaries |
| `/usr/lib` | Libraries |
| `/usr/include` | Header files |
| `/usr/lib/*pkg*` | Modules, plugins, etc. |
| `/usr/share/doc/*pkg*` | Application documentation |
| `/usr/share/info` | GNU Info system files |
| `/usr/share/licenses/*pkg*` | Application licenses |
| `/usr/share/man` | Manpages |
| `/usr/share/*pkg*` | Application data |
| `/var/lib/*pkg*` | Persistent application storage |
| `/etc/*pkg*` | Configuration files for *pkg* |
| `/opt/*pkg*` | Large self-contained packages |

- More than one configuration file → use a subdirectory `/etc/$pkgname` (or the conventional alternative, such
  as `/etc/httpd/`), and list them in `backup` without the leading slash.
- A package must **never contain** `/bin`, `/sbin`, `/dev`, `/home`, `/srv`, `/media`, `/mnt`, `/proc`, `/root`,
  `/selinux`, `/sys`, `/tmp`, `/var/tmp`, `/run`. Runtime state under `/run` or `/var/lib` is created with
  tmpfiles.d (see [webapp.md](webapp.md)).
- Install a copy of the license to `usr/share/licenses/$pkgname/` — makepkg's `purge`/`docs` handling does not
  do this for you.

## What makepkg does for you

Do not redo these steps in `package()`:

1. Checks `depends`, `makedepends` (and `checkdepends`) are installed
2. Downloads the sources
3. Checks integrity (checksums, PGP)
4. Extracts
5. Runs `prepare()` (patching)
6. Runs `build()` and `package()` into a fake root
7. Strips symbols from binaries and libraries
8. Compresses man/info pages
9. Generates the package metadata (`.PKGINFO`)
10. Compresses the fake root into `pkgver-pkgrel-arch.pkg.tar.zst`
11. Stores the package in `PKGDEST` (the working directory by default)

## Architecture

`arch=('x86_64')` when the package contains anything architecture-specific (compiled code, byte-code with
C extensions, prebuilt binaries); `arch=('any')` for scripts and data only. The AUR only accepts packages that
support `x86_64`.

## Licenses

- The `license` array names the **upstream license of the packaged software** (not the license of your PKGBUILD),
  using **SPDX identifiers**: `license=('MIT')`, `license=('GPL-2.0-or-later' 'LGPL-2.1-or-later')`. A license
  not in the SPDX list is written `license=('custom:fieldname')`, where `fieldname` is the file copied to
  `/usr/share/licenses/$pkgname/`.
- The **package sources themselves** (PKGBUILD, patches, unit files you wrote) are licensed separately. Arch
  packages use `0BSD` via a `LICENSE` file plus a `REUSE.toml` (RFC 0040, RFC 0052; `pkgctl license setup` /
  `pkgctl license check` on Arch hosts). For the AUR this is **encouraged** — a package without a license (or
  with a different one) cannot be promoted to the official repositories. Files taken from upstream (icons,
  patches) keep the upstream license.

## Reproducible builds

- Prefer deterministic builds; makepkg exports `SOURCE_DATE_EPOCH` — use it instead of `date` when the build
  needs a timestamp.
- Check reproducibility on Arch hosts with `makerepropkg <pkgfile>` (devtools) or `repro -f <pkgfile>`
  (archlinux-repro). Not available on Manjaro — skip, but keep the build free of timestamps, random paths and
  user-dependent settings (that is why the Rust/Go pages export `CARGO_TARGET_DIR`, `RUSTUP_TOOLCHAIN`,
  `GOPATH`).

## Dependency auditing (supplement)

Not in the manual; practical commands for finding direct dependencies. Run them on the **built package**, not
on your working tree.

```bash
pkg=$(makepkg --packagelist)            # path(s) of the package file(s) just built

# 1. What the package ships and which ELF files it contains
pacman -Qlp "$pkg"
bsdtar -tf "$pkg" | grep -E '\.(so|so\.[0-9.]+)$|/bin/[^/]+$'   # libraries and executables

# 2. Shared libraries the ELF files need → map each to its owning package
bsdtar -xf "$pkg" -C "$PWD/_inspect"
find _inspect -type f -exec file {} + | grep -E 'ELF|script' 
readelf -d _inspect/usr/bin/foo | grep NEEDED
pacman -Qoq /usr/lib/libfoo.so.6          # → owning package; or: pacman -Fq /usr/lib/libfoo.so.6
pactree -r libfoo                         # is it pulled in by something you already depend on? (do not rely on it)

# 3. Interpreted code: imports, shebangs and invoked tools
grep -rhoE '^(import|from) [a-z0-9_.]+' _inspect/usr/lib/python*/site-packages/<pkg> | sort -u
grep -rhoE '^#!.*' _inspect | sort -u     # shebang interpreters must be in depends (python, bash, sh …)

# 4. Lint for missing and redundant dependencies
namcap "$pkg"
```

- `namcap` "missing dependency" / "dependency detected and not included" and "dependency already satisfied"
  are the two error classes to fix; "library-no-package-associated" means a bundled copy of a system library
  (unbundle it, see [rust.md](rust.md#unbundling-cc-libraries)).
- On Arch hosts with `devtools`: `find-libdeps "$pkg"` and `find-libprovides "$pkg"` do steps 1–2 in one go.
- Always check the result against upstream's own list (`pyproject.toml`, `Cargo.toml` `[dependencies]`,
  `package.json` `dependencies`, `go.mod`, `README`) — runtime lists go to `depends`, build-only tools to
  `makedepends`, test-only tools to `checkdepends`.
