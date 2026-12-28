# Haskell package guidelines

**Source:** [Haskell package guidelines](https://manual.archlinux.page/package-guidelines/haskell/) — Arch
Developer Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) first.

## Naming

Libraries: `haskell-libraryname` — the Hackage name in lowercase (`_hkgname=stm-delay` →
`pkgname=haskell-$_hkgname`).

## Architecture

Every Haskell library or program is architecture-dependent: `arch=('x86_64')`.

## Source

Hackage is the preferred source:

```bash
_hkgname=stm-delay
source=("https://hackage.haskell.org/packages/archive/$_hkgname/$pkgver/$_hkgname-$pkgver.tar.gz")
```

## Creating packages

Use `arch-hs` — it generates PKGBUILDs for a Hackage package *and* its unpackaged dependencies:

```bash
arch-hs -o /path/to/workdir library_name
```

If it fails with an `IOException` about a missing `.cabal/packages` directory: install `cabal-install` and
run `cabal update`. Keep the Hackage index fresh (`cabal update`) — `arch-hs` maintains its data with
`cabal-install`.

## Updating packages — read before the first bump

Haskell upgrades differ from every other ecosystem:

- When a library changes its build flags or version, **all dependent packages and their transitive
  dependents — including `makedepends` and `checkdepends` — must be rebuilt**, in the right order.
- The latest releases of libraries often do not work together. Upgrade **incrementally, in small steps**,
  and read the changelogs. The more reverse dependencies, the more care.
- When an incompatibility surfaces during rebuilds and is non-trivial, revert and document it (bumpbuddy
  ticket).

Tools:

```bash
arch-hs-diff library_name old_version new_version   # dependency / metadata diff between two versions
arch-hs-sync check                                  # [extra] versions vs. Hackage versions
genrebuild -H haskell-basement                      # what has to be rebuilt, and in which order
```

## PKGBUILD — library example

Libraries packaged for Arch exist to be used by *packaged* Haskell programs; use `arch-hs` to produce this
shape rather than writing it by hand.

```bash
# Maintainer: Your Name <youremail@domain.com>
_hkgname=stm-delay
pkgname=haskell-$_hkgname
pkgver=
pkgrel=1
license=()
arch=('x86_64')
url="https://hackage.haskell.org/package/$_hkgname"
depends=(ghc-libs)
makedepends=(ghc)
source=("https://hackage.haskell.org/packages/archive/$_hkgname/$pkgver/$_hkgname-$pkgver.tar.gz")
sha256sums=()

build() {
    cd "$_hkgname-$pkgver"

    runhaskell Setup configure -O --enable-shared --enable-debug-info --enable-executable-dynamic --disable-library-vanilla \
        --prefix=/usr --docdir="/usr/share/doc/$pkgname" --datasubdir=$pkgname --enable-tests \
        --dynlibdir=/usr/lib --libsubdir=\$compiler/site-local/\$pkgid \
        --ghc-option=-optl-Wl\,-z\,relro\,-z\,now \
        --ghc-option='-pie'

    runhaskell Setup build $MAKEFLAGS
    runhaskell Setup register --gen-script
    runhaskell Setup unregister --gen-script
    sed -i -r -e "s|ghc-pkg.*update[^ ]* |&'--force' |" register.sh
    sed -i -r -e "s|ghc-pkg.*unregister[^ ]* |&'--force' |" unregister.sh
}

check() {
    cd "$_hkgname-$pkgver"
    runhaskell Setup test
}

package() {
    cd "$_hkgname-$pkgver"

    install -D -m744 register.sh "$pkgdir/usr/share/haskell/register/$pkgname.sh"
    install -D -m744 unregister.sh "$pkgdir/usr/share/haskell/unregister/$pkgname.sh"
    runhaskell Setup copy --destdir="$pkgdir"
    install -D -m644 "LICENSE" "${pkgdir}/usr/share/licenses/${pkgname}/LICENSE"
    rm -f "${pkgdir}/usr/share/doc/${pkgname}/LICENSE"
}
```

Notes on the flags:

- `--enable-shared --disable-library-vanilla --dynlibdir=/usr/lib` — dynamic libraries only (so programs can
  share them), installed into `/usr/lib`.
- `--ghc-option=-optl-Wl\,-z\,relro\,-z\,now --ghc-option='-pie'` — the hardening flags from
  [security.md](security.md) passed to the linker; full RELRO for Haskell is still an open problem upstream.
- `register.sh`/`unregister.sh` are installed to `/usr/share/haskell/{,un}register/` so the GHC package
  database is updated by hooks, not by an `.install` script.

## Checklist

- [ ] `pkgname=haskell-<hackage name>`, lowercase; `arch=('x86_64')`
- [ ] PKGBUILD generated/updated with `arch-hs`; Hackage index current (`cabal update`)
- [ ] `depends=(ghc-libs)`, `makedepends=(ghc)` (+ what the `.cabal` file requires beyond the GHC bundle)
- [ ] Register/unregister scripts installed under `/usr/share/haskell/`
- [ ] Reverse dependencies identified (`genrebuild -H <pkg>`) before bumping a library
