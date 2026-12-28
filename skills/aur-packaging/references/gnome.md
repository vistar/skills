# GNOME package guidelines

**Source:** [GNOME package guidelines](https://manual.archlinux.page/package-guidelines/gnome/) — Arch Developer
Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) and [meson.md](meson.md) first.

## Source URL

Released tarball from the GNOME mirror — `${pkgver%.*}` strips the *micro* version (`3.28.0` → `3.28`):

```bash
source=("https://download.gnome.org/sources/$pkgname/${pkgver%.*}/$pkgname-$pkgver.tar.xz")
```

Or a **specific commit** from the project's repository — this is *not* a VCS package, because the pinned
commit neither follows development branches nor updates `pkgver`:

```bash
url="https://gitlab.gnome.org/GNOME/$pkgname"
makedepends=(git)
_commit=hash_of_a_commit  # tags/X.Y.Z
source=("git+${url}.git#commit=$_commit")
md5sums=('SKIP')

pkgver() {
    cd $pkgname
    git describe --tags | sed 's/-/+/g'
}
```

- Adapt `pkgver()` to the repository's tagging ([vcs.md § Git](vcs.md#git)).
- `git` in `makedepends` and `SKIP` for the git entry are mandatory, as for any VCS source. (The manual shows
  `md5sums`; use `sha256sums=('SKIP')`/`b2sums=('SKIP')` — or a real checksum, since a pinned commit is
  deterministic — for consistency.)
- GNOME moved from `git.gnome.org` to `gitlab.gnome.org`; update old URLs.

## Build system

Most active GNOME software uses **Meson**; some still use the GNU Build System (autotools). Follow
[meson.md](meson.md) even when the application is written in another language — a GNOME app written in Rust
is built with `meson`, not with `cargo` ([rust.md](rust.md) does not apply).

## Schemas and caches — leave them to pacman hooks

| Thing | What to do |
|---|---|
| **GSettings schemas** | Nothing. Dependencies are already satisfied through GTK (3/4). `--disable-schemas-compile` is no longer needed. Never call `glib-compile-schemas` in an `.install` file — hooks recompile the database (since glib2 2.48.0-2). |
| **GConf schemas** (legacy) | Add `gconf` to `depends`; keep schemas out of the system database with `make GCONF_DISABLE_MAKEFILE_SCHEMA_INSTALL=1 DESTDIR="${pkgdir}" install` in `package()`. Never call `gconfpkg` in `.install` (hook since gconf 3.2.6-4). |
| **ScrollKeeper** (legacy GTK2) | `gnome-doc-utils` in `makedepends`; nothing to run (rarian reads OMF directly). `./configure --disable-scrollkeeper` skips the docs. |
| **GTK icon cache** | Nothing — hook since gtk-update-icon-cache 3.20.3-2. Do not add `gtk-update-icon-cache` to `depends` (gtk3/gtk4 already pull it). |
| **`.desktop` files / MIME database** | Nothing — hook since desktop-file-utils 0.22-2. Do not add `desktop-file-utils` to `depends`. |

## AppStream / metainfo validation

GNOME applications validate their metainfo file during `meson test` when `appstream-util` is present. Add it
to `checkdepends` so the check actually runs:

```bash
checkdepends=(appstream-glib)
```

Detect the need with `grep -R appstream-util`, in `data/meson.build`, or from the meson summary line
`Program appstream-util found: NO`.

## Checklist

- [ ] Source from `download.gnome.org` (tarball) or a pinned `#commit=` on `gitlab.gnome.org`
- [ ] Built with `arch-meson`/`meson setup` per [meson.md](meson.md), regardless of the implementation language
- [ ] No `glib-compile-schemas`, `gconftool`/`gconfpkg`, `gtk-update-icon-cache`, `update-desktop-database`
      in an `.install` file; no redundant `depends` on those tools
- [ ] `checkdepends=(appstream-glib)` when a metainfo file is shipped
