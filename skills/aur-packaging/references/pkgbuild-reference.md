# PKGBUILD reference (pacman 7.1)

**Sources:** `PKGBUILD(5)`, `makepkg(8)`, `makepkg.conf(5)` shipped with pacman 7.1.0, and
`/usr/share/pacman/*.proto`, read 2026-12-24. This is the *syntax* companion to the policy in
[general-guidelines.md](general-guidelines.md).

## Minimal skeleton

Adapted from `/usr/share/pacman/PKGBUILD.proto`. Delete every array you do not use before publishing.

```bash
# Maintainer: Your Name <youremail@domain.com>
pkgname=NAME
pkgver=VERSION
pkgrel=1
pkgdesc=""
arch=('x86_64')                 # or 'any'
url=""
license=('MIT')                 # SPDX identifier
depends=()
makedepends=()
checkdepends=()
optdepends=()
source=("$pkgname-$pkgver.tar.gz")
sha256sums=()

prepare() {                     # patching, vendoring fixes — optional
    cd $pkgname-$pkgver
}

build() {                       # optional for arch=('any') packages
    cd $pkgname-$pkgver
    ./configure --prefix=/usr
    make
}

check() {                       # optional: runs between build() and package()
    cd $pkgname-$pkgver
    make -k check
}

package() {                     # mandatory
    cd $pkgname-$pkgver
    make DESTDIR="$pkgdir" install
}
```

Mandatory fields: `pkgname`, `pkgver`, `pkgrel`, `arch`. Mandatory function: `package()`.

## Fields

| Field | Notes |
|---|---|
| `pkgname` | Name, or an **array** for split packages. Characters `a-z0-9@._+-`, never starting with `.` or `-`, lowercase. |
| `pkgbase` | Split packages only; defaults to the first `pkgname`. Used in file names and as the AUR repository name. |
| `pkgver` | Upstream version. No `:`, `/`, `-` or whitespace (letters, digits, `.`, `_`, `+`). May be produced by `pkgver()`. |
| `pkgrel` | Positive integer, optional sub-release `x.y`. Distro-specific. |
| `epoch` | Positive integer, default 0 — only when the version scheme regresses. |
| `pkgdesc` | One line, no package name, ≲80 chars. |
| `arch` | `('x86_64')`, `('any')`, plus ports (`aarch64`, `armv7h`, `i686`, `riscv64`…). AUR: must include `x86_64`. |
| `url` | Project home page. |
| `license` | SPDX array; non-SPDX → `('custom:name')` with the text installed as `/usr/share/licenses/$pkgname/name`. |
| `install` | `.install` scriptlet file name; lives next to the PKGBUILD — **not** listed in `source`. |
| `changelog` | Changelog file; same rule as `install`. |
| `source` | Local file names or URLs. `filename::url` renames on download. Archives are extracted automatically unless in `noextract`. `.sig`, `.sign`, `.asc` files verify the neighbouring source. VCS form `dir::vcs+url#fragment?query`. |
| `noextract` | Source entries that must be copied but not unpacked. |
| `validpgpkeys` | Full 40-hex **uppercase** fingerprints, no spaces. When non-empty, **only** these keys are accepted and the GnuPG trust database is ignored. Subkey signatures are matched against the primary key. |
| `cksums` `md5sums` `sha256sums` `sha512sums` `b2sums` … | One entry per `source` item, same order. `SKIP` disables the check for that file (only for VCS tip sources and signatures). Generate with `updpkgsums` or `makepkg -g`. |
| `depends` | Runtime. `name`, `name>=1.2`, `name=1.2`. A bare `libfoo.so` entry gets its version appended automatically by makepkg. |
| `makedepends` | Build-time only. |
| `checkdepends` | Test-suite only; installed only when `check()` runs. |
| `optdepends` | `'package: short reason'` — informational, printed on install. |
| `provides` | Virtual names, `name=version` (only `=`). |
| `conflicts` | Cannot coexist; versioned allowed. |
| `replaces` | Honoured by `-Syu` only — see the AUR rule in [aur-submission.md](aur-submission.md). |
| `groups` | Install several packages by one name. |
| `backup` | Config files **without** leading `/` (`'etc/foo/foo.conf'`); preserved as `.pacsave`/`.pacnew`. |
| `options` | Override `makepkg.conf` defaults: `!strip`, `!lto`, `debug`, `!debug`, `!buildflags`, `!makeflags`, `!zipman`, `emptydirs`, `staticlibs`, `!docs`, `!libtool`, `ccache`, `distcc`. |
| `xdata` | `key=value` metadata for third-party tools (`pkgtype` is reserved for makepkg). |

Any field that is an array accepts architecture-specific variants: `source_x86_64=()`, `sha256sums_x86_64=()`,
`depends_x86_64=()`, `options_x86_64=()` …

## Functions — order and environment

makepkg runs, in this order:

1. `verify()` — optional custom source authentication, in `$startdir`, before extraction (non-zero = fail).
2. download, checksum + PGP verification, extraction
3. `prepare()` — patching; skipped with `--noextract`
4. `pkgver()` — prints the new version (VCS packages); updates `pkgver` for all later steps
5. `build()`
6. `check()` — only when the `check` build-environment option is on (default) and `--nocheck` was not given
7. `package()` / `package_<name>()` — the only stage that runs under `fakeroot`; `$pkgdir` is valid here only
8. tidy-up (strip, compress man pages, purge), metadata, compression

Rules that follow from the implementation:

- Functions run with **`errexit`** (`set -e`): the first failing command aborts the build with
  `ERROR: A failure occurred in build()`. Append `|| true` to commands that are allowed to fail.
- The working directory is `$srcdir` (`cd $pkgname-$pkgver` first).
- Declaring your own variables/functions: `local` inside functions, `_` prefix at the top level.
- Variables provided by makepkg: `srcdir`, `pkgdir`, `CARCH`, `CFLAGS`, `CXXFLAGS`, `LDFLAGS`, `CPPFLAGS`,
  `MAKEFLAGS`, `RUSTFLAGS`, `SOURCE_DATE_EPOCH` (always exported: your value, else the build time), `PKGDEST`,
  `SRCDEST`. `$startdir` is deprecated — use relative paths or `$srcdir`.
- Everything a function calls must be in `makedepends` (or `checkdepends` for `check()`).

## Split packages

```bash
pkgname=('foo' 'foo-doc')
pkgbase=foo
pkgver=…
makedepends=(git gtk-doc)

build() { … }

package_foo() {
    cd $pkgbase-$pkgver
    make DESTDIR="$pkgdir" install
}

package_foo-doc() {
    pkgdesc="Documentation for foo"
    cd $pkgbase-$pkgver
    make DESTDIR="$pkgdir" install-doc
}
```

`pkgdesc`, `arch`, `url`, `license`, `groups`, `depends`, `optdepends`, `provides`, `conflicts`, `replaces`,
`backup`, `options`, `install`, `changelog` may be re-assigned inside `package_<name>()`. Everything needed to
**build** must be in the global `depends`/`makedepends` — makepkg does not look at split `depends` before
building. In the AUR, one git repository holds the whole pkgbase.

## Install scriptlet

`install=$pkgname.install` with any of `pre_install`, `post_install`, `pre_upgrade`, `post_upgrade`,
`pre_remove`, `post_remove` (template: `/usr/share/pacman/proto.install`). Argument: the new full version
(`pkgver-pkgrel`, or `epoch:pkgver-pkgrel`); the `*_upgrade` functions also get the old version. During an
upgrade no install/remove function runs. Use it for **messages and unavoidable setup only** — icon, desktop,
font and systemd reloads are done by pacman hooks.

## makepkg — everyday options

| Option | Effect |
|---|---|
| `-s`, `--syncdeps` | Install missing `depends`/`makedepends`/`checkdepends` through pacman (needs root). |
| `-i`, `--install` | Install the built package afterwards (`--needed`, `--asdeps` are passed to pacman). |
| `-f`, `--force` | Overwrite an existing package file. |
| `-C`, `--cleanbuild` | Remove `$srcdir` before building — guarantees a fresh extraction. |
| `-c`, `--clean` | Remove work files and directories after a successful build. |
| `-o`, `--nobuild` | Download, extract, run `prepare()` only. |
| `-e`, `--noextract` | Skip extraction and `prepare()`, reuse what is in `$srcdir`. |
| `-g`, `--geninteg` | Generate checksums (for the array type already present). |
| `--verifysource` | Download and verify integrity, nothing else. |
| `-R`, `--repackage` | Repackage `pkg/` without rebuilding. |
| `-L`, `--log` | Log every function to `pkgbase-…-<function>.log`. |
| `--holdver` | Do not update VCS sources. |
| `--check` / `--nocheck` | Force / skip `check()`. |
| `--noprepare`, `--noverify` | Skip `prepare()` / `verify()`. |
| `--printsrcinfo` | Print `.SRCINFO` (no download, no `pkgver()` run) — `makepkg --printsrcinfo > .SRCINFO`. |
| `--packagelist` | Print the package file path(s) the build would produce. |
| `-S`, `--allsource` | Source-only tarball (without / with downloaded sources). |
| `-r`, `--rmdeps` | Remove dependencies that `-s` installed. |
| `-A`, `--ignorearch` | Build even if `arch` lacks `$CARCH`. |
| `-p <file>`, `-D <dir>` | Alternative build script / working directory. |
| `--skipinteg` `--skipchecksums` `--skippgpcheck` | Disable integrity checks — **never** for a package you or others will install. |

`makepkg` refuses to run as root; it reads `PKGBUILD` in the current directory.

## makepkg.conf

Locations, later ones override: `/etc/makepkg.conf`, `/etc/makepkg.conf.d/*.conf`,
`$XDG_CONFIG_HOME/pacman/makepkg.conf`, `~/.makepkg.conf`. What to know:

- `PACKAGER="Name <mail>"` — stored in every built package.
- `MAKEFLAGS="-j2"` (Manjaro default) / `NPROC` — bump per user for faster builds; the PKGBUILD itself never
  sets `-j`.
- `BUILDENV=(!distcc color !ccache check !sign)` — `check` on means `check()` runs; `sign` creates `.sig`.
- `OPTIONS=(strip docs !libtool !staticlibs emptydirs zipman purge !debug lto)` — per-package overrides via
  `options=()`.
- `CFLAGS`/`LDFLAGS` carry the hardening flags (see [security.md](security.md)).
- `PKGDEST`, `SRCDEST`, `BUILDDIR`, `LOGDEST` redirect artefacts out of the package directory — useful, but
  `.SRCINFO`/`PKGBUILD` always stay together in the git work tree.

## .SRCINFO

A flat, sorted, tab-indented dump of the metadata; the AUR web interface and helpers read **this file**, not
the PKGBUILD. Regenerate after every change (`makepkg --printsrcinfo > .SRCINFO`) and commit it together with
the PKGBUILD. Empty arrays are omitted.

```
pkgbase = demo-hello
	pkgdesc = Demo package for a linter test
	pkgver = 1.0
	pkgrel = 1
	url = https://example.org/demo-hello
	arch = any
	license = MIT
	depends = bash

pkgname = demo-hello
```

Split packages get one `pkgname = …` block each. For VCS packages the `pkgver` line is the value written in
the PKGBUILD — keep it current.

## File placement recipes (supplement)

```bash
# binaries — install creates parents and sets the mode
install -Dm755 target/release/foo "$pkgdir/usr/bin/foo"
install -Dm755 -t "$pkgdir/usr/bin/" build/foo build/bar        # several files, same mode

# data, docs, license
install -Dm644 -t "$pkgdir/usr/share/$pkgname" config.example.toml
install -Dm644 -t "$pkgdir/usr/share/doc/$pkgname" README.md CHANGELOG.md
install -Dm644 LICENSE "$pkgdir/usr/share/licenses/$pkgname/LICENSE"

# desktop entry and icon (hooks update the caches)
install -Dm644 foo.desktop "$pkgdir/usr/share/applications/foo.desktop"
install -Dm644 foo.svg "$pkgdir/usr/share/icons/hicolor/scalable/apps/foo.svg"

# man page — do not gzip it yourself (zipman option does)
install -Dm644 foo.1 "$pkgdir/usr/share/man/man1/foo.1"

# systemd, users, runtime dirs
install -Dm644 foo.service "$pkgdir/usr/lib/systemd/system/foo.service"
install -Dm644 foo.sysusers "$pkgdir/usr/lib/sysusers.d/foo.conf"
install -Dm644 foo.tmpfiles "$pkgdir/usr/lib/tmpfiles.d/foo.conf"
```

Patches:

```bash
source=("https://…/$pkgname-$pkgver.tar.gz"
        "fix-build.patch")
sha256sums=('…' '…')

prepare() {
    cd $pkgname-$pkgver
    # https://github.com/owner/repo/issues/123 — explanation, who wrote the patch
    patch -Np1 -i "$srcdir/fix-build.patch"
}
```

Create a patch by editing a copy of the extracted tree and running `git diff` (or
`diff -u original patched > fix-build.patch`) — keep it minimal and link the upstream ticket.

Cleanup after `make install`:

```bash
rm "$pkgdir/usr/share/doc/$pkgname/INSTALL"        # not needed in the package
rm -r "$pkgdir/usr/lib/python3.14/site-packages/$pkgname/tests"
find "$pkgdir" -name '*.pyc' -delete                # usually not necessary; prefer upstream options
```

Modes: executables `0755`, everything else `0644`, directories `0755`; no setuid bits unless essential;
`namcap` reports world-writable files and other bad permissions.
