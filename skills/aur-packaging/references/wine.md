# Wine (Windows programs) package guidelines

**Source:** [Wine package guidelines](https://manual.archlinux.page/package-guidelines/wine/) — Arch Developer
Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) and
[non-free.md](non-free.md) first (Win32 binaries; projects with source are usually ported instead).

## Check before packaging

- **License** — does it allow repackaging? Usually a text file in the install directory; if silent, proceed.
  If it forbids removing files, delete unneeded ones (uninstallers) in `post_install`; if it forbids
  repackaging outright, the whole install must happen in `post_install` and `build()` only copies.
- **Installer** — a plain archive beats any installer. Otherwise search for silent-install flags; failing that,
  try unpacking the installer (see [non-free.md § Unpacking](non-free.md#unpacking)).
- **Portability / cleanness** — a program is *portable* when it never writes the registry or outside its
  directory; *clean* when it never writes into its own directory (settings go to the user folder). Check
  [Portable Freeware](https://www.portablefreeware.com/). A program can be both, neither, or either alone.

## The concept

Treat the program's files as data that Wine interprets (like JVM + bytecode): install to
`/usr/share/$pkgname`, let each user's script prepare `$HOME/.$pkgname`, and start through a small script in
`/usr/bin/$pkgname` — so every user has their own settings and never breaks others.

### Installing

No installer → just decompress into `$pkgdir/usr/share/$pkgname` with correct permissions:

```bash
find "$pkgdir"/usr/share -type f -exec chmod 644 "{}" \;
find "$pkgdir"/usr/share -type d -exec chmod 755 "{}" \;
```

Installer required → run it against a throwaway Wine environment in `$srcdir`:

```bash
install -m755 -d "$srcdir"/tmp "$srcdir"/tmp/env "$srcdir"/tmp/local
export WINEPREFIX="$srcdir"/tmp/env
export XDG_DATA_HOME="$srcdir"/tmp/local
wine "$srcdir"/installer.exe /silentoptions
```

If the registry keys it set are not needed, copy `…/tmp/env/drive_c/Program Files/programname` only;
otherwise copy the registry files too. `tmp/local` collects menu icons/desktop files — copy those as well.
No silent install at all → ship the archive for manual installation with checks before blindly copying
(user may have pressed Cancel).

### The `/usr/bin` launcher

Portable program:

```bash
#!/bin/bash
unset WINEPREFIX
if [ ! -d "$HOME"/.programname ] ; then
    mkdir -p "$HOME"/.programname
    #prepare the environment here
fi
WINEDEBUG=-all wine "$HOME"/.programname/programname "$@"
```

Clean program:

```bash
#!/bin/bash
export WINEPREFIX="$HOME"/.programname/wine
if [ ! -d "$HOME"/.programname ] ; then
    mkdir -p "$HOME"/.programname/wine
    wineboot -u
    #copy the registry file if needed
fi
WINEDEBUG=-all wine /usr/share/programname "$@"
```

Neither → combine both ideas; writes-nothing-at-all → skip the `if` and start from `/usr/share`.
Rules of thumb for environment preparation: read-only file → symlink; written file → copy; unused → ignore.
Windows programs can be fickle about paths — sometimes symlinks must live directly inside
`$HOME/.programname/wine/drive_c/Program Files/programname`. Example trade-off: μTorrent is clean by default
but tiny; symlinking the exe and creating an empty `settings.dat` makes it portable in `$HOME/.utorrent`.

[unionfs-fuse](https://aur.archlinux.org/packages/unionfs-fuse/) can automate this (base dir in `/usr/share`,
written files overlayed into `$HOME/.programname`) — at the cost of a dependency and a loaded fuse module.
Mount/unmount it correctly if you use it.

## Full example (eMule — neither clean nor portable, installer-less zip available)

```bash
# Maintainer: You <youremail>
pkgname=emule
pkgver=0.49b
pkgrel=1
pkgdesc="One of the biggest and most reliable peer-to-peer file sharing
clients around the world."
arch=('x86_64')
url="https://www.emule-project.net"
depends=(wine)
makedepends=(unzip)
source=(emule https://sourceforge.net/projects/emule/files/eMule/$pkgver/eMule$pkgver.zip)
noextract=()
options=(!strip)

build() {
    rm -f src/eMule"$pkgver"/license* #It is GPL

    install -d -m755 pkg/usr/share/emule
    cp -ra src/eMule"$pkgver"/* pkg/usr/share/emule
    find pkg/usr/share/emule -type d -exec chmod 755 "{}" \;
    find pkg/usr/share/emule -type f -exec chmod 644 "{}" \;

    install -d -m755 pkg/usr/bin
    install -m755 emule pkg/usr/bin
}
```

The `emule` launcher file (copied to `/usr/bin`):

```bash
#!/bin/bash
export WINEARCH=win32 WINEPREFIX="$HOME/.emule/wine"

if [ ! -d "$HOME"/.emule ] ; then
    mkdir -p "$HOME"/.emule/wine || exit 1
    #Each user will have its config, we copy the default file since emule
    #needs to write here.
    cp -r /usr/share/emule/config "$HOME"/.emule || exit 1
    #We symlink the files emule needs to read to work
    ln -s /usr/share/emule/emule.exe "$HOME"/.emule/emule || exit 1
    ln -s -T /usr/share/emule/lang "$HOME"/.emule/lang || exit 1
    ln -s -T /usr/share/emule/webserver "$HOME"/.emule/webserver || exit 1
fi

wine "$HOME"/.emule/emule "$@"
```

Optionally add `.install` messages (e.g. known UI quirks) or ship a tuned default configuration.

## Gecko / Mono prompts

Unless the software needs a browser engine or .NET runtime (`wine-gecko`, `wine-mono`), suppress the
first-run dialogs with a DLL override in the launcher:

```bash
export WINEDLLOVERRIDES="mshtml="          # no Gecko
export WINEDLLOVERRIDES="mscoree="         # no Mono
export WINEDLLOVERRIDES="mscoree,mshtml="  # neither
```

(`winecfg` → set mscoree/mshtml to Disable achieves the same per user.)

Find precedent packages: `https://aur.archlinux.org/rpc/v5/search/wine?by=depends`.

## Checklist

- [ ] License allows repackaging (or the whole install moved into `post_install`)
- [ ] Program files in `/usr/share/$pkgname` with `0644`/`0755`; `options=('!strip')`
- [ ] Per-user launcher in `/usr/bin` setting `WINEPREFIX`/`WINEARCH`, `WINEDEBUG=-all`, preparing `$HOME/.$pkgname`
- [ ] Read-only files symlinked, written files copied
- [ ] `WINEDLLOVERRIDES` set when Gecko/Mono prompts are unwanted
