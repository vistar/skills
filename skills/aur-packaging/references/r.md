# R package guidelines

**Source:** [R package guidelines](https://manual.archlinux.page/package-guidelines/r/) — Arch Developer Manual,
reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) first.

Everything comes from the package's `DESCRIPTION` file (`tools::CRAN_package_db()` inside R, or the CRAN /
Bioconductor PACKAGES indices).

## Naming

`r-<Package field from DESCRIPTION, lowercased>` (`_cranname=Tibble` → `r-tibble`).

## Version

From the `Version` field. R allows `:` and `-` in versions — both invalid in a PKGBUILD; convert to `.` or `_`
(the templates use `${_cranver//[:-]/.}`).

## Architecture

`NeedsCompilation: yes` on the CRAN page → `arch=('x86_64')`; otherwise usually `arch=('any')`.

## Dependencies

| DESCRIPTION field | PKGBUILD |
|---|---|
| `Depends`, `Imports`, `LinkingTo` (R packages) | `depends` (`r-<lowercase name>`) |
| `Suggests` | `optdepends` |
| `SystemRequirements` | real system packages in `depends`/`makedepends` (check manually) |
| — | `gcc-fortran` is needed by some packages although `DESCRIPTION` does not list it |

Base: `depends=(r)` plus every listed R package; `makedepends` for compilers/tooling.

## Source

```bash
# CRAN
source=("https://cran.r-project.org/src/contrib/${_cranname}_${_cranver}.tar.gz")
# Bioconductor (software) / (annotation data)
source=("https://bioconductor.org/packages/release/bioc/src/contrib/${_bcname}_${_bcver}.tar.gz")
source=("https://bioconductor.org/packages/release/data/annotation/src/contrib/${_bcname}_${_bcver}.tar.gz")
```

(MRAN snapshots, `https://cran.microsoft.com/snapshot/<date>/src/contrib/…`, build even when out of date —
use only with a reason.)

## Templates

### CRAN

```bash
_cranname=
_cranver=
pkgname=r-${_cranname,,}
pkgver=${_cranver//[:-]/.}
pkgrel=1
pkgdesc=""
arch=()
url="https://cran.r-project.org/package=${_cranname}"
license=()
depends=(r)
makedepends=()
optdepends=()
source=("https://cran.r-project.org/src/contrib/${_cranname}_${_cranver}.tar.gz")
sha256sums=('')

build() {
    R CMD INSTALL ${_cranname}_${_cranver}.tar.gz -l "${srcdir}"
}

package() {
    install -dm0755 "${pkgdir}/usr/lib/R/library"

    cp -a --no-preserve=ownership "${_cranname}" "${pkgdir}/usr/lib/R/library"
}
```

### Bioconductor

Same body; change the variables and source URL:

```bash
_bcname=
_bcver=
pkgname=r-${_bcname,,}
pkgver=${_bcver//[:-]/.}
url="https://bioconductor.org/packages/${_bcname}"
source=("https://bioconductor.org/packages/release/bioc/src/contrib/${_bcname}_${_bcver}.tar.gz")
```

Both install the built library to `/usr/lib/R/library/<name>/` — R packages belong there, not under `/usr/lib/R/site-library`.

## Tips

- A whole Bioconductor package set is available through the unofficial
  [bioarchlinux](https://wiki.archlinux.org/title/Unofficial_user_repositories#bioarchlinux) repository —
  useful to check how packages are built there before making your own.

## Checklist

- [ ] `r-<lowercase package>`; version with `:`/`-` converted to `.`/`_`
- [ ] `arch` from `NeedsCompilation`; `depends=(r …)`, `Suggests` → `optdepends`
- [ ] Source from CRAN/Bioconductor with checksum; library lands in `/usr/lib/R/library/<name>/`
- [ ] `cp -a --no-preserve=ownership` used for the installed library
