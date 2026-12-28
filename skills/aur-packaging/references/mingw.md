# MinGW (Windows cross-compilation) package guidelines

**Source:** [MinGW package guidelines](https://manual.archlinux.page/package-guidelines/mingw/) — Arch Developer
Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) first.

The standard toolchain is **mingw-w64** + GCC/libstdc++ + binutils (`mingw-w64-headers`, `mingw-w64-crt`,
`mingw-w64-gcc`, `mingw-w64-binutils` — all in the repos; AUR provides the rest). Alternatives: Clang with an
`*-w64-mingw32` triple (no Windows compiler runtimes in the `clang` package), `mingw-w64-rust` (AUR; rustup
users instead do `rustup target add x86_64-pc-windows-gnu`), plain `go` works as-is. Other AUR families:
`llvm-mingw-w64-*` (LLVM/libc++, aarch64) and `mingw-w64-clang-aarch64-*` (Arch clang/lld/llvm; generated,
binary repo at Martchus/PKGBUILDs).

## Naming

`mingw-w64-<pkgname>`; static-only variants get `-static`.

## Rules

- `depends` includes `mingw-w64-crt` (unless another dependency pulls it).
- `makedepends` includes `mingw-w64-gcc` — unless you use the wrappers `mingw-w64-configure`,
  `mingw-w64-cmake`, `mingw-w64-meson`, `mingw-w64-make`, `mingw-w64-qt6-base` (AUR), which pull it in.
- `options=('!strip' '!buildflags' 'staticlibs')` — always.
- `pkgdesc` = upstream description + `" (mingw-w64)"`; `pkgver` follows the **official Arch package** (not
  upstream, not testing).
- Build **both 32-bit and 64-bit** variants of libraries, and **both shared and static** libraries.
- Everything under the `/usr/${_arch}-w64-mingw32` prefix. `arch=('any')` — except packages containing
  executables that must run on the build host.
- DLLs → `/usr/${_arch}-w64-mingw32/bin` (runtime libraries); import libraries (`.dll.a`) →
  `.../lib`. Delete unneeded docs (`rm -r "$pkgdir"/usr/${_arch}-w64-mingw32/share/{doc,info,man}`) —
  cross packages are for the compiler, keep them small.
- Modular packages: optional build deps → `makedepends` **and** `optdepends`, subtracted from `depends`
  (example: `mingw-w64-qt6-base`).
- `*-config` scripts → symlink from `$pkgdir/usr/${_arch}/bin/` to `$pkgdir/usr/bin/${_arch}-*-config`.
- autoconf projects: pass `--build="$CHOST"` explicitly (savannah #108405) or use `mingw-w64-configure`.
- Strip explicitly in `package()` with the target strip (`${_arch}-strip`), iterating with `find` —
  DLLs: `--strip-unneeded *.dll`; static libs: `-g *.a`.
- When shared and static builds conflict (headers/CMake configs differ), install static libs into
  `/usr/${_arch}-w64-mingw32/static` or split a `-static` package.

## Templates

### Autotools (mingw-w64-configure)

```bash
pkgname=mingw-w64-foo
pkgver=1.0
pkgrel=1
pkgdesc="Foo bar (mingw-w64)"
arch=('any')
url="http://www.foo.bar"
license=('GPL')
makedepends=('mingw-w64-configure')
depends=('mingw-w64-crt')
options=('!strip' '!buildflags' 'staticlibs')
source=("http://www.foo.bar/foobar.tar.gz")
sha256sums=('8f32d4617390d1c2d16f26a27ab60d97807b35440d45891fa340fc2648b04406')

_architectures=${MINGW_W64_ARCHS:-x86_64-w64-mingw32}

build() {
    cd foo-$pkgver
    for _arch in ${_architectures}; do
        mkdir -p build-${_arch} && pushd build-${_arch}
        ${_arch}-configure ..
        make
        popd
    done
}

package() {
    cd "foo-$pkgver"
    for _arch in ${_architectures}; do
        make DESTDIR="${pkgdir}" install -C build-${_arch}
        ${_arch}-strip --strip-unneeded "$pkgdir"/usr/${_arch}/bin/*.dll
        ${_arch}-strip -g "$pkgdir"/usr/${_arch}/lib/*.a
    done
}
```

### CMake (mingw-w64-cmake)

```bash
makedepends=('mingw-w64-cmake')

build() {
    cd foo-$pkgver
    for _arch in ${_architectures}; do
        ${_arch}-cmake -B build-${_arch} .
        cmake --build build-${_arch}
    done
}

package() {
    cd "foo-$pkgver"
    for _arch in ${_architectures}; do
        DESTDIR="${pkgdir}" cmake --install build-${_arch}
        ${_arch}-strip --strip-unneeded "$pkgdir"/usr/${_arch}/bin/*.dll
        ${_arch}-strip -g "$pkgdir"/usr/${_arch}/lib/*.a
    done
}
```

(Replace the `http://` example source with `https://` in real packages.)

## Checklist

- [ ] `mingw-w64-` prefix; pkgdesc suffixed `(mingw-w64)`; pkgver matches the official Arch package
- [ ] `options=('!strip' '!buildflags' 'staticlibs')`; `mingw-w64-crt` in depends
- [ ] Both architectures (i686 + x86_64) and both shared + static built
- [ ] All files under `/usr/${_arch}-w64-mingw32/`; DLLs in `bin/`, `.dll.a` in `lib/`; no docs shipped
- [ ] Stripped with `${_arch}-strip`, not the host strip
