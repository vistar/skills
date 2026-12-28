# Meson package guidelines

**Source:** [Meson package guidelines](https://manual.archlinux.page/package-guidelines/meson/) — Arch Developer
Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) first.

Meson does not build itself; it generates files for a back end (ninja by default) and is commonly used by GNOME
and freedesktop software.

## Requirements

```bash
makedepends=(meson)        # + other build dependencies; ninja is pulled in by meson
```

## prepare() — download subprojects

If the project has downloadable `subprojects/*.wrap`, fetch them so the later stages run offline:

```bash
prepare() {
    meson subprojects download --sourcedir=$pkgname-$pkgver
}
```

Only needed when the subprojects are actually built, not when they are a fallback for a system library you
list in `makedepends` instead.

## build()

Arguments: **options**, **source directory** (`$pkgname-$pkgver`, `.`, …), **build directory** (`build`,
`_build`, …). Source and build directory may be given in either order — meson detects which is which.

`--prefix=/usr` is mandatory: packages must not install to `/usr/local`.

### `meson` directly

```bash
build() {
    meson setup --prefix=/usr --buildtype=plain build $pkgname-$pkgver
    meson compile -C build
}
```

- `meson setup` is the configure step; plain `meson <args>` still works but is ambiguous and deprecated since
  Meson 0.64.
- `--buildtype=plain` keeps the distro `CFLAGS` (no extra `-O3`, no `-g`) — change only if you know why.
- `meson compile` wraps the back end (ninja).

### `arch-meson` wrapper

`arch-meson` ships in the `meson` package — a "highly opinionated wrapper for Arch Linux packaging". It runs
`meson setup` with the options an Arch package normally wants:

```
--prefix /usr  --libexecdir lib  --sbindir bin  --buildtype plain
--auto-features enabled  --wrap-mode nodownload
-D b_pie=true  -D python.bytecompile=1
```

```bash
build() {
    arch-meson $pkgname-$pkgver build
    meson compile -C build
}
```

Consequences: every optional feature whose dependency is installed gets enabled (add the *disabled* ones
explicitly with `-Dfeature=disabled`, or list the dependencies in `makedepends`), and `--wrap-mode nodownload`
makes the build fail if a subproject was not downloaded in `prepare()`.

### Software-specific options

Beyond the [built-in options](https://mesonbuild.com/Builtin-options.html), a project may define its own in
`meson.options` (Meson ≥ 1.1) or `meson_options.txt` — look for `option(...)` entries and pass them as
`-Dkey=value`:

```bash
arch-meson $pkgname-$pkgver build -Dgtk_doc=true
```

`meson configure build` lists the options of an already configured build directory.

## check()

```bash
check() {
    meson test -C build --print-errorlogs
}
```

`build` must be the same build directory as in `build()`; `--print-errorlogs` shows the output of failing
tests. Run only if the project ships a test suite.

## package()

```bash
package() {
    meson install -C build --destdir "$pkgdir"
}
```

`DESTDIR="$pkgdir" meson install -C build` is equivalent. Check whether something else needs installing
(e.g. a license file, a shipped systemd unit under `build/`).

## Troubleshooting

`ERROR: Function does not take positional arguments.` — since Meson 0.60 positional arguments are an error;
commonly an invalid first argument to `i18n.merge_file()` that must be removed. Patch `meson.build`, publish the
patched PKGBUILD **and** contribute the patch upstream so the next release does not need it.

## Template

```bash
makedepends=(meson)

build() {
    arch-meson $pkgname-$pkgver build
    meson compile -C build
}

check() {
    meson test -C build --print-errorlogs
}

package() {
    meson install -C build --destdir "$pkgdir"
}
```

Example packages: `gstreamer`, `gnome-desktop`, `networkmanager`, `xorg-server`.

## Checklist

- [ ] `makedepends=(meson)`; subprojects downloaded in `prepare()` if they are built
- [ ] `arch-meson … build` or `meson setup --prefix=/usr --buildtype=plain …`
- [ ] Same build directory used in `build()`, `check()`, `package()`
- [ ] `check()` uses `meson test -C build --print-errorlogs`
- [ ] Project-specific options (docs, introspection, systemd) set deliberately from `meson.options`
