# VCS package guidelines

**Source:** [VCS package guidelines](https://manual.archlinux.page/package-guidelines/vcs/) — Arch Developer
Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) first, then the page for the
project's language/build system (`python.md`, `rust.md`, `cmake.md` …) — a `foo-git` package combines both.
Prototype: `/usr/share/pacman/PKGBUILD-vcs.proto`.

Use a VCS source either to build the **latest development branch** (`-git` package) or to build a **pinned
release** from a tag/commit (then the package name has no suffix; see *Pinned release* below).

## Naming

Suffix the package name with the VCS: `-bzr`, `-cvs`, `-darcs`, `-git`, `-hg`, `-svn` — **unless the package
fetches a specific release**.

## Versioning

- Format `RELEASE.rREVISION`, where `REVISION` increases monotonically with the source tree (a VCS revision
  does). The `r` delimiter keeps versions monotonic when upstream starts tagging: `0.1.r456 > r454`, while
  `0.1.456 < 454`.
- No releases and no tags → `0.rREVISION` or just `rREVISION`. Releases but no tags → derive the release
  version from the project files.
- If the resulting package changes after editing dependencies, URL or sources, update `pkgver`; if `pkgver`
  did not change since the last PKGBUILD update, bump `pkgrel` instead.
- `makepkg --holdver` keeps the already checked-out revision (no network update of VCS sources).
- **AUR:** never push a commit that is only a `pkgver` bump for a VCS package — users get the new revision on
  their next build anyway. Commit only real changes (build process, dependencies, fixes).

## Conflicts, provides, dependencies

```bash
# for fluxbox-git:
conflicts=('fluxbox')
provides=("fluxbox=${pkgver}")
# generic form for pkgname=foo-git
conflicts=("${pkgname%-git}")
provides=("${pkgname%-git}=$pkgver")
```

- `provides` should carry the version so that packages depending on `foo>=x` are satisfied.
- `replaces=()` generally causes unnecessary problems — avoid it.
- Add the VCS client to `makedepends` (`git`, `subversion`, `mercurial`, `bzr`, …).

## Authentication and security

- CVS: use `anonymous:@` in the cvsroot to avoid a password prompt.
- Branch tip sources are not static: `sha256sums=('SKIP')` for the VCS entry is accepted **only** here.
- Pinning a tag/commit lets you keep a real checksum (see below) — prefer that for reproducibility.

## VCS sources

Shallow clones and sparse checkouts are **not supported** by makepkg (FS#34677, BBS#254881).

```bash
source=('[folder::][vcs+]url[#fragment]')
```

- `folder` (optional) — local directory name (default is the repository name).
- `vcs+` — required when the URL scheme does not name the VCS (`git+https://…`).
- `url` — remote or local repository.
- `#fragment` (optional) — pin the checkout. Per `PKGBUILD(5)`: git `branch=`, `commit=`, `tag=`; fossil
  `branch=`, `commit=`, `tag=`; hg `branch=`, `revision=`, `tag=`; svn `revision=`; bzr `revision=`.
- `?signed` (git only) — verify the checked-out revision's PGP signature against `validpgpkeys`
  (`git+https://…#tag=$tag?signed` or `…?signed#tag=$tag`).

Supported VCS: Bazaar, Git, Subversion, Fossil, Mercurial. Anything else must be cloned manually in `prepare()`.

```bash
source=("$pkgname::git+https://project_url#branch=project_branch")
```

makepkg clones into `$SRCDEST` (the working directory unless set in `makepkg.conf`), copies it into `$srcdir`,
and leaves the local clone untouched — no `-build` directory trick needed.

> **Never use `$pkgver` in the `folder` part**: `pkgver()` may change `pkgver`, and later functions could no
> longer find the directory.

## pkgver()

`pkgver()` prints the new version; makepkg runs it after extraction and `prepare()`. You must still declare
`pkgver=` with the most recent value — that is what `.SRCINFO` records.

### Git

Most recent annotated tag reachable from `HEAD`:

```bash
pkgver() {
    cd "$pkgname"
    git describe --long --abbrev=7 | sed 's/\([^-]*-g\)/r\1/;s/-/./g'
}
# 2.0.r6.ga17a017
```

Include lightweight tags with `--tags`. If tags carry a prefix (`v`, project name), cut it off:

```bash
git describe --long --abbrev=7 | sed 's/^v//;s/\([^-]*-g\)/r\1/;s/-/./g'
```

No tags — count commits:

```bash
pkgver() {
    cd "$pkgname"
    printf "r%s.%s" "$(git rev-list --count HEAD)" "$(git rev-parse --short=7 HEAD)"
}
# r1142.a17a017
```

Both, for repositories that may get tagged later (bash-only):

```bash
pkgver() {
    cd "$pkgname"
    ( set -o pipefail
      git describe --long --abbrev=7 2>/dev/null | sed 's/\([^-]*-g\)/r\1/;s/-/./g' ||
      printf "r%s.%s" "$(git rev-list --count HEAD)" "$(git rev-parse --short=7 HEAD)"
    )
}
```

### Mercurial / Subversion / Bazaar

```bash
printf "r%s.%s" "$(hg identify -n)" "$(hg identify -i)"      # r2813.75881cc5391e
printf "r%s" "$(svnversion | tr -d 'A-z')"                     # r8546
printf "r%s" "$(bzr revno)"
```

Fallback of last resort — commit date (`date +%Y%m%d`): it does not identify the tree, avoid it.

## Pinned release from a git tag

For a release package built from git (e.g. because only tags are signed) — see
[general-guidelines.md § Sources](general-guidelines.md#sources):

```bash
_tag=1234567890123456789012345678901234567890   # git rev-parse "v$pkgver"
source=("git+https://github.com/owner/repo.git?signed#tag=$_tag")
b2sums=('SKIP')                                  # or a real checksum — see below
```

`git archive`-style deterministic exports (tags and commits) can carry a normal checksum: run `updpkgsums`
like for any file. A `branch=` fragment cannot be checksummed — use `SKIP`.

## Tips

### Git submodules

Add every submodule URL to `source` (check `.gitmodules` for the registered name — it may differ from the
repository name) and point the submodule at it in `prepare()`:

```bash
source=("git+https://example.org/main-project/main-project.git"
        "git+https://example.org/lib-dependency/lib-dependency.git")

prepare() {
    cd main-project
    git submodule init
    git config submodule.libs/libdep.url "$srcdir/lib-dependency"
    git -c protocol.file.allow=always submodule update
}
```

For nested submodules repeat the three commands inside the submodule's path (`cd libs/libdep`), after the
parent has been updated.

### Git LFS

```bash
makedepends=(... git-lfs)

prepare() {
    git lfs install --local
    git remote add network-origin https://example.org/upstream/lfs/repo
    git lfs pull network-origin
}
```

## Checklist

- [ ] Suffix matches the VCS (`-git`, `-svn` …); `provides`/`conflicts` name the non-VCS package
- [ ] `makedepends` has the VCS client (`git`, …) and `git-lfs` when needed
- [ ] `sha256sums=('SKIP')` only for the VCS entry
- [ ] `pkgver()` yields `RELEASE.rREVISION[.gHASH]`, sorts monotonically, and `pkgver=` holds the current value
- [ ] No `$pkgver` in the source `folder` part; no shallow clone / sparse checkout
- [ ] Pinned builds use `#tag=<full object hash>` (or `#commit=`), preferably `?signed` + `validpgpkeys`
- [ ] Submodules listed in `source`, wired in `prepare()`
