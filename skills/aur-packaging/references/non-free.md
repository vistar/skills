# Non-free application package guidelines

**Source:** [Non-free application package guidelines](https://manual.archlinux.page/package-guidelines/non-free/)
— Arch Developer Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) and
[aur-submission.md](aur-submission.md) first. Wine-specific advice: [wine.md](wine.md).

## Before you package non-free software at all

- Prefer free alternatives and actively maintained software; many commercial games have open-source engines
  (pair engine + original assets), old games run in ScummVM.
- Keep it simple: if packaging needs more hacks than installing the original, don't.

Why package it anyway: clean install/removal via pacman instead of manual downloads; pacman's file tracking,
updates and cache; a public place (AUR) to share fixes and knowledge.

## Naming — the `-bin` rule for non-free

- Search the AUR first and follow established naming conventions of the family (don't invent `gish-hb` when
  every sibling is `*-hib`).
- **When sources are not available, do NOT use the `-bin` suffix.** A `-bin` package implies a source-based
  package may exist alongside. If non-free software later open-sources, the existing binary package yields its
  name to the new source package and renames itself to `-bin`.

## File placement

Analyze sibling packages first. Avoid `/opt` unless you accept its hacks (e.g. chgrp the package directory to
`root:games` so group members can write into the game folder).

## Files that cannot be downloaded by makepkg

Never ask for passwords or make `build()` interactive (no network access is a legitimate setup; interactivity
is discouraged and annoying). Prefer installer scripts + `.install` files.

### Only available as a distributed archive/installer

Add it to `source` under a renamed local scheme so the AUR file list doesn't duplicate its name:

```bash
source=(... "$originalname::local://$originalname")
```

`local://` behaves like no scheme: the user manually places the file next to the PKGBUILD. `file://` allows a
custom `DLAGENTS` handler for the protocol. There are no hard rules choosing between them. Pin a comment on
the AUR page (`Need archive/installer to work.`) and explain the details in the PKGBUILD.

### Only available on optical media

Ship an installer script and an `.install` file; the user inserts the disk when prompted.

### Several ways to obtain

Copying from disk / downloading / unpacking in `build()` is possible but discouraged — same reasons. Installer
script + `.install` wins. Examples: `worldofgoo` (user-provided file).

## Custom DLAGENTS

Vendors block automated downloads (User-Agent bans, temporary links). `DLAGENTS` (see `makepkg.conf(5)`) works
around this — **but** the agent string is split on spaces, so user-agents with spaces/parentheses/slashes
cannot be expressed. This does **not** work:

```bash
DLAGENTS=("http::/usr/bin/curl -A 'Mozilla/4.0 (compatible; MSIE 8.0; Windows NT 6.1)' -fLC - --retry 3 --retry-delay 3 -o %o %u")
```

Shortened, working:

```bash
DLAGENTS=("http::/usr/bin/curl -A 'Mozilla' -fLC - --retry 3 --retry-delay 3 -o %o %u")
```

Temporary-link resolution:

```bash
DLAGENTS=("http::/usr/bin/wget -r -np -nd -H %u")
```

Analyze the HTTP flow that produces the final link, then emulate it with curl (see `decklink-sdk`,
`jlink-software-and-documentation` in the AUR). A DLAGENT may also just print a helpful error for a file the
user must provide (`ttf-ms-win10`).

## Unpacking installers

`file <unknown>` first, then:

| Tool | Unpacks |
|---|---|
| `bsdtar` / `bsdunzip` (libarchive — always installed) | `.iso` images; zip (`bsdunzip -O` for non-UTF-8) |
| `--appimage-extract` flag | `.AppImage` bundles |
| `unzip`, `unrar` | SFX archives of those formats |
| `cabextract` | most `.cab` (including `.exe`-named) |
| `unshield` | InstallShield CAB |
| `7zip` (`7z`) | many formats; NSIS `.exe` installers; even sections of PE files (`.exe`/`.dll`) |
| `upx -d` | UPX-compressed executables |
| `innoextract` | Inno Setup installers (GOG games) |

## Icons for .desktop files

Proprietary software often has no standalone icon; extract `.ico` resources from the executable with icoutils:

```bash
wrestool -x --output=icon.ico -t14 executable.exe
```

## Auto-bumping pkgver

Vendors often ship version-less URLs (`NonFreePackageWithPoorFileName.exe`) whose content changes — the same
problem VCS packages solve, and `pkgver()` solves it the same way
([vcs.md](vcs.md#pkgver-function)).

From the installer's PE version field (readpe AUR package):

```bash
pkgver=VERSION
makedepends=('readpe')

pkgver() {
    peres -v -f csv "${srcdir}/NonFreePackageWithPoorFileName.exe" \
        | awk -F , '/^Product Version,/ { print $2 }'
}
```

From the nested main executable (extracted in `prepare()`):

```bash
pkgver=VERSION
makedepends=('p7zip' 'pev')

prepare() {
    mkdir -p "${srcdir}/${pkgname}-unpacked"
    7z x -o"${srcdir}/${pkgname}-unpacked" "${srcdir}/NonFreePackageWithPoorFileName.exe"
}

pkgver() {
    peres -v -f csv "${srcdir}/${pkgname}-unpacked/NonFreeApp.exe" \
        | awk -F , '/^Product Version,/ { print $2 }'
}
```

From a Debian package file:

```bash
pkgver=VERSION
makedepends=('dpkg')
source=('https://example.com/vendor/nonfree-app-latest.deb')

pkgver() {
    # shellcheck disable=SC2016
    dpkg-deb --show --showformat='${Version}' nonfree-app-latest.deb | tr - .
}
```

## Checklist

- [ ] No `-bin` suffix for source-less non-free software; naming follows the AUR family convention
- [ ] User-supplied archives via `local://` + pinned AUR comment; no interactive `build()`
- [ ] Installer handled with the right unpacker (`7z`, `innoextract`, `cabextract`, …); `file` first
- [ ] Icon extracted with `wrestool` when none is shipped
- [ ] `pkgver()` auto-bump set up when the URL carries no version
