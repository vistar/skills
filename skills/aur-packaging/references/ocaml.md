# OCaml package guidelines

**Source:** [OCaml package guidelines](https://manual.archlinux.page/package-guidelines/ocaml/) — Arch Developer
Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) first.

## Naming

Libraries: `ocaml-<modulename>`. Applications: the program name. Lowercase.

## File placement

- Libraries go to **`/usr/lib/ocaml`** — installing to `/usr/lib/ocaml/site-lib` is deprecated.
- Install with **`ocaml-findlib`**: it carries the library metadata that other OCaml software depends on and
  reads a `META` file from the source archive. Missing `META`? Take it from the Debian/Ubuntu/Fedora package or
  write one — and ask upstream to include it.
- Install into `OCAMLFIND_DESTDIR` (see the findlib template below).

### OASIS projects

OASIS `configure` ignores `DESTDIR` (oasis#493); pass `--destdir` to `./configure` instead:

```bash
build() {
    cd "${srcname}-${pkgver}"
    ./configure --prefix /usr --destdir "$pkgdir"
}
```

## Bytecode vs native — options and depends

| What the package distributes | options | depends |
|---|---|---|
| Any bytecode produced (`*.cmt*`, `*.cmo`, `*.cmx`, executables with bytecode) | `('!strip')` — stripping corrupts bytecode | `ocaml` |
| Native binary only | default (strip fine) | no `ocaml` needed (still `makedepends`) |
| Both native and bytecode | `('!strip')` | `ocaml` |

`arch` is `x86_64` in almost every case: bytecode-only distribution is essentially nonexistent; `any` only for
packages shipping uncompiled source (rare, e.g. some libraries).

## Templates

### Dune (the common modern build system)

A project may build several findlib "packages"; for release builds list them all with `-p` (dune errors out if
you forget some — see [ocaml-cairo](https://archlinux.org/packages/?name=ocaml-cairo) for a multi-package
example):

```bash
pkgname=ocaml-<package name>
pkgver=4.2
pkgrel=1
license=('')
arch=('x86_64')
pkgdesc="An OCaml Package"
url=""
depends=('ocaml')
makedepends=('dune')
source=()
options=('!strip')
sha256sums=()

build() {
    cd "${pkgname}-${pkgver}"
    dune build -p package1,package1-extension,package2
}

package() {
    cd "${pkgname}-${pkgver}"
    DESTDIR="${pkgdir}" dune install --prefix "/usr" --libdir "/usr/lib/ocaml" --docdir "/usr/share/doc"
}
```

### Plain findlib

```bash
pkgname=ocaml-<package name>
makedepends=('ocaml-findlib')
options=('!strip')

OCAMLFIND_DESTDIR="${pkgdir}$(ocamlfind printconf destdir)"

build() {
    cd "${pkgname}-${pkgver}"
    mkdir -p "$OCAMLFIND_DESTDIR"
    ./configure --prefix=/usr
    make
}

package() {
    cd "${pkgname}-${pkgver}"
    env DESTDIR="${pkgdir}" \
        OCAMLFIND_DESTDIR="$OCAMLFIND_DESTDIR" \
        make install
}
```

Many OCaml packages need extra `make`/`make install` arguments; and remember to drop `!strip` and adjust
`arch` when no bytecode is produced.

## Checklist

- [ ] `ocaml-` prefix for libraries; `arch=('x86_64')` unless pure source
- [ ] Bytecode present → `options=('!strip')` and `depends` includes `ocaml`
- [ ] Libraries installed to `/usr/lib/ocaml` through findlib (`OCAMLFIND_DESTDIR`) or
      `dune install --libdir /usr/lib/ocaml`
- [ ] Dune release builds list every findlib package with `-p a,b,c`
- [ ] OASIS projects use `./configure --destdir` instead of relying on `DESTDIR` in `make install`
