# CMake package guidelines

**Source:** [CMake package guidelines](https://manual.archlinux.page/package-guidelines/cmake/) — Arch Developer
Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) first. KDE/Qt projects:
[kde.md](kde.md) adds the KDE-specific conventions.

Typical flow: run `cmake` once to configure (it checks dependencies and generates build files), then build with
the generated backend (`make`, or `ninja`). Add `cmake` to `makedepends`.

## Undesired default: `-DCMAKE_BUILD_TYPE=Release`

Each CMake build type appends its own flags to `CFLAGS`/`CXXFLAGS`. `Release` appends **`-O3`**, which overrides
Arch's `-O2` from `makepkg.conf` and can cause regressions — even when upstream's own instructions show it.

The default build type is `None`, which appends nothing. Solutions, in order of preference:

1. **Omit `CMAKE_BUILD_TYPE`**, or set it explicitly to `None` when the project forces `Release` when unset.
   - `None` does not define `NDEBUG`, which may embed source paths in the binary → makepkg warns
     `Package contains reference to $srcdir`.
   - Some projects define required flags for `Release` (`CMAKE_C_FLAGS_RELEASE`, `CMAKE_CXX_FLAGS_RELEASE`) and
     break or misbehave with `None`.
2. If upstream does not initialise `CMAKE_C_FLAGS_RELEASE` / `CMAKE_CXX_FLAGS_RELEASE` itself, keep the `Release`
   type but neutralise only the optimisation flag: `-DCMAKE_C_FLAGS='-DNDEBUG'` (and the CXX variant) — this
   preserves the user's `-O2` and any build-type flags upstream appends later.
3. If upstream hardcodes `-O2` for `Release`, `-DCMAKE_BUILD_TYPE=Release` is fine — after verifying.

Some software only works with `Release`, some breaks with `None` — test both.

### Verifying

Look at `build/CMakeCache.txt`, or build verbosely (`make VERBOSE=1`, `ninja -v`) and compare the commands of the
`Release` and `None` builds. Confirm `-O2` (not `-O3`) and `-D_FORTIFY_SOURCE=3` appear; when several
optimisation flags are shown, **the last one wins**.

## Prefix and library directories

```bash
-DCMAKE_INSTALL_PREFIX=/usr     # CMake defaults to /usr/local — never allowed
-DCMAKE_INSTALL_LIBDIR=lib      # when the project installs to /usr/lib64
```

## Tips

### `-B` / `-S` and an options array

`-B` creates the build directory (no `mkdir` needed), `-S` sets the source directory (no `cd` needed). A local
array keeps options readable and commentable:

```bash
build() {
    local cmake_options=(
        -B build
        -S $pkgname-$pkgver
        # Any other options required to build a project may follow
    )
    cmake "${cmake_options[@]}"
    cmake --build build
}
```

### `-Wno-author`

Suppresses warnings meant for upstream CMake authors; safe to ignore as a packager.

### Insecure RPATH

`namcap` flags `RPATH` entries in built binaries (see [security.md](security.md#rpath--runpath)). Try
`-DCMAKE_SKIP_INSTALL_RPATH=YES` **or** `-DCMAKE_SKIP_RPATH=YES` — one of them, see which works.

### Listing options

`cmake -LAH` in the source tree prints every "visible" option with help text
(`cmake -LAH >options.txt 2>&1` to keep it). Use it to find `-DENABLE_FOO=ON`-style switches instead of
guessing.

### No downloads during the build

`FetchContent` downloads extra sources at build time; everything must instead be fetched by makepkg through
`source`. Add the resource to `source` with its checksum and point CMake at it:

```bash
source=(
    ...
    "https://example.com/foo.tar.gz"
)
sha256sums=(
    ...
    "cf051bf611a94884ba5e4c2d03932d14e83875c5b77f0fdf55c404cad0e4a6e6"
)
```

```bash
cmake -B build -S "$pkgname-$pkgver" \
    -DFETCHCONTENT_FULLY_DISCONNECTED=ON \
    -DFETCHCONTENT_SOURCE_DIR_FOO="$srcdir/foo"
```

`FETCHCONTENT_FULLY_DISCONNECTED=ON` makes the build fail on any download you missed, instead of silently
fetching it; `FETCHCONTENT_SOURCE_DIR_<UPPERCASE_NAME>` supplies the local copy.

## Template

For C/C++ projects that define no required flags for the `Release` type:

```bash
makedepends=(cmake)

build() {
    local cmake_options=(
        -B build
        -S $pkgname-$pkgver
        -W no-author
        -D CMAKE_BUILD_TYPE=None
        -D CMAKE_INSTALL_PREFIX=/usr
    )
    cmake "${cmake_options[@]}"
    cmake --build build
}

check() {
    local excluded_tests=""
    local ctest_flags=(
        --test-dir build
        # show the stdout and stderr when the test fails
        --output-on-failure
        # execute tests in parallel
        --parallel $(nproc)
        # exclude problematic tests
        --exclude-regex "$excluded_tests"
    )
    ctest "${ctest_flags[@]}"
}

package() {
    DESTDIR="$pkgdir" cmake --install build
}
```

`check()` only works when the project uses `enable_testing()` / `add_test()` in `CMakeLists.txt`.

## Autotools / plain Makefile (supplement)

Not covered by the manual; the standard shape from `/usr/share/pacman/PKGBUILD.proto`:

```bash
build() {
    cd $pkgname-$pkgver
    ./configure --prefix=/usr --sysconfdir=/etc --localstatedir=/var
    make
}

check() {
    cd $pkgname-$pkgver
    make -k check
}

package() {
    cd $pkgname-$pkgver
    make DESTDIR="$pkgdir" install
}
```

- `make install` must not write outside `DESTDIR` (`install` targets that run `ldconfig`, `update-desktop-database`
  or `gtk-update-icon-cache` on the host are harmless no-ops but should be reported upstream).
- For `qmake` projects: `qmake6 PREFIX=/usr … && make && make INSTALL_ROOT="$pkgdir" install`.

Example packages in the official repos: `i2pd`, `libmysofa`.

## Checklist

- [ ] `makedepends` contains `cmake` (and `ninja` if `-G Ninja`)
- [ ] No `CMAKE_BUILD_TYPE=Release` unless verified to keep `-O2`; build log shows `-D_FORTIFY_SOURCE=3 -O2`
- [ ] `-DCMAKE_INSTALL_PREFIX=/usr` present; nothing installed under `/usr/local`
- [ ] No `FetchContent` download at build time (`FETCHCONTENT_FULLY_DISCONNECTED=ON`)
- [ ] `namcap` reports no RPATH
- [ ] `check()` runs `ctest --test-dir build --output-on-failure`
