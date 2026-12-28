# KDE package guidelines

**Source:** [KDE package guidelines](https://manual.archlinux.page/package-guidelines/kde/) — Arch Developer
Manual, reviewed 2026-12-24. **The manual flags this page as out of date (it still references KDE 4)**, so this
file has two layers: the rules that come from the manual, and *current practice* verified on 2026-12-24 against
the official Arch PKGBUILDs (`konsole`, `kconfig`, `kcalutils`) and a Plasma 6 installation. Read
[general-guidelines.md](general-guidelines.md) and [cmake.md](cmake.md) first.

## From the manual

### Naming of third-party KDE packages

| Kind | Name | Makes the package |
|---|---|---|
| Plasma widget (Plasmoid) | `plasma6-applets-<widgetname>` | recognizable as Plasma 6 and distinct from official packages |
| KRunner runner | `plasma6-runners-<runnername>` | same |
| Service menu | `kf6-servicemenus-<servicename>` | recognizable as KF6-related |
| Plasma theme | `plasma6-themes-<themename>` | same |

Other theme-related AUR names are inconsistent — check what exists
(`https://aur.archlinux.org/packages?K=plasma6-themes`) before choosing. Renaming an existing AUR package is a
*merge request* on the package page.

### Build directory

Build out of source:

```bash
prepare() {
    mkdir -p build
}

build() {
    cd build
    cmake ../${pkgname}-${pkgver}
}
```

- Every package must set `CMAKE_INSTALL_PREFIX=/usr`.
- **Do not set the build type** — that makes CMake honour `CFLAGS`, `CPPFLAGS` etc. (see [cmake.md](cmake.md)).

### Icons and `.desktop` files

Install icons and `.desktop` files plainly; pacman hooks update the caches. Do **not** run
`update-desktop-database` / icon cache updates from an `.install` file — the hooks would run them a second
time.

## Current practice (supplement, verified 2026-12-24)

### Package names in the Arch repositories

- **KDE Frameworks 6 libraries have no prefix**: `kconfig`, `kcoreaddons`, `ki18n`, `kio`, `kservice`,
  `kxmlgui`, `kirigami`, `kguiaddons`, `plasma5support` … (group `kf6`). Do not write `kf6-kio` — that package
  does not exist. Map CMake targets to packages by dropping the namespace: `KF6::KIO` → `kio`,
  `Qt6::Widgets` → `qt6-base`, `Plasma::Plasma` → `libplasma`.
- Qt 6 modules: `qt6-base`, `qt6-declarative`, `qt6-multimedia`, `qt6-webengine`, … Headers ship with the
  module itself; there are no `-devel` packages.
- Plasma: `plasma-workspace`, `plasma-desktop`, `plasma5support`, `libplasma`. KDE Gear applications keep the
  upstream name (`konsole`, `kate`, `kdenlive`).
- Check with `pacman -Ss '^k'`, `pacman -Qq | grep -E '^(k|plasma|qt6)'`, or
  `pacman -Fq /usr/lib/cmake/KF6KIO` (file database).

### Upstream sources and signatures

```bash
# KDE Gear (applications)
source=(https://download.kde.org/stable/release-service/$pkgver/src/$pkgname-$pkgver.tar.xz{,.sig})
# Frameworks
source=(https://download.kde.org/stable/frameworks/${pkgver%.*}/$pkgname-$pkgver.tar.xz{,.sig})
# Plasma
source=(https://download.kde.org/stable/plasma/$pkgver/$pkgname-$pkgver.tar.xz{,.sig})

sha256sums=('…' 'SKIP')
validpgpkeys=(CA262C6C83DE4D2FB28A332A3A6A4DB839EAA6D7  # Albert Astals Cid <aacid@kde.org>
              F23275E4BF10AFC1DF6914A6DBD2CE893E2D1C87  # Christoph Feck <cfeck@kde.org>
              D81C0CB38EB725EF6691C385BB463350D6EF31EF) # Heiko Becker <heiko.becker@kde.org>
```

These three keys sign KDE release-service tarballs. A third-party KDE application hosted elsewhere (GitHub,
own domain) uses **its own** tarball, signature and fingerprints — never copy these keys to an unrelated
package.

### Build — the shape official packages use

```bash
makedepends=(extra-cmake-modules kdoctools)

build() {
    cmake -B build -S $pkgname-$pkgver \
        -DBUILD_TESTING=OFF
    cmake --build build
}

package() {
    DESTDIR="$pkgdir" cmake --install build
}
```

- `extra-cmake-modules` (ECM) defaults the install prefix to `/usr`, which is why official PKGBUILDs omit
  `CMAKE_INSTALL_PREFIX`. Passing it explicitly is harmless and protects you when a project does not use ECM.
- Frameworks add `-DCMAKE_INSTALL_LIBEXECDIR=lib` so helpers land in `/usr/lib` (general rule: no
  `/usr/libexec`).
- Official packages skip tests for build speed. For the AUR keep `-DBUILD_TESTING=ON` and add
  `ctest --test-dir build --output-on-failure` in `check()` whenever the tests pass; otherwise drop `check()`
  rather than shipping one that fails.
- `kdoctools` builds the handbook; `qt6-tools` / `doxygen` are only needed for API documentation.

### Skeleton for a third-party Qt 6 / KF 6 application

```bash
makedepends=(cmake extra-cmake-modules kdoctools)

build() {
    local cmake_options=(
        -B build
        -S $pkgname-$pkgver
        -D CMAKE_BUILD_TYPE=None
        -D CMAKE_INSTALL_PREFIX=/usr
        -D CMAKE_INSTALL_LIBEXECDIR=lib
        -D BUILD_TESTING=ON
    )
    cmake "${cmake_options[@]}"
    cmake --build build
}

check() {
    ctest --test-dir build --output-on-failure
}

package() {
    DESTDIR="$pkgdir" cmake --install build
}
```

Find the right KF6/Qt6 packages from `CMakeLists.txt` (`find_package(KF6 REQUIRED COMPONENTS …)`) and the
link errors during the first build; every linked library must also appear in `depends`
(`kconfig`, `kcoreaddons`, `ki18n`, `kwidgetsaddons`, `kxmlgui`, `qt6-base`, `gcc-libs`, `glibc`, …).

### Plasma widgets, runners, service menus, themes

| Kind | Typical build | Install location |
|---|---|---|
| QML-only widget (`plasma6-applets-*`) | none — `arch=('any')`, `depends=(plasma-workspace)` | `/usr/share/plasma/plasmoids/<org.kde.name>/` |
| C++ widget | ECM + `qt6-declarative`, `libplasma`, KF6 libs | `/usr/lib/qt6/plugins/plasma/applets/` + QML in `/usr/share/plasma/plasmoids/` |
| D-Bus runner (`plasma6-runners-*`) | usually none | `/usr/share/krunner/dbusplugins/*.desktop` |
| C++ runner / KCM | ECM | `/usr/lib/qt6/plugins/plasma/` (`kcms/`, …) |
| Service menu (`kf6-servicemenus-*`) | none — a `.desktop` file | `/usr/share/kservices6/ServiceMenus/` |
| Plasma desktop theme (`plasma6-themes-*`) | none | `/usr/share/plasma/desktoptheme/<name>/` |
| Global theme | none | `/usr/share/plasma/look-and-feel/<name>/` |
| Color scheme | none | `/usr/share/color-schemes/` |
| Aurorae window decoration | none | `/usr/share/aurorae/themes/` |

Real example from the AUR (`plasma6-applets-window-title`):

```bash
pkgname=plasma6-applets-window-title
pkgver=0.9.0
pkgrel=2
pkgdesc="Plasma 6 applet that shows the application title and icon for active window"
arch=(any)
url="https://github.com/dhruv8sh/plasma6-window-title-applet"
license=(GPL)
depends=(plasma-workspace)
source=(https://github.com/dhruv8sh/plasma6-window-title-applet/archive/refs/tags/v$pkgver.tar.gz)
sha256sums=('…')

package() {
  _pkgdir="$pkgdir/usr/share/plasma/plasmoids/org.kde.windowtitle"
  install -d "$_pkgdir"
  cp -a plasma6-window-title-applet-$pkgver/. "$_pkgdir/"
  rm "$_pkgdir/README.md"
}
```

Use `SPDX` identifiers for new packages (`license=('GPL-2.0-or-later')`), unlike the older example above.

## Checklist

- [ ] Name follows the table (`plasma6-applets-…`, `plasma6-runners-…`, `kf6-servicemenus-…`, `plasma6-themes-…`)
- [ ] Dependencies use Arch names (`kio`, not `kf6-kio`; `libplasma` for Plasma::Plasma)
- [ ] `makedepends` has `extra-cmake-modules` (+ `kdoctools` for docs); out-of-source `-B build`
- [ ] Install prefix `/usr`, nothing under `/usr/libexec` or `/usr/local`
- [ ] No icon/desktop cache updates in an `.install` file
- [ ] QML-only packages are `arch=('any')`; C++ ones `arch=('x86_64')`
