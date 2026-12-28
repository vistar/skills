# CLR (.NET/Mono) package guidelines

**Source:** [CLR package guidelines](https://manual.archlinux.page/package-guidelines/clr/) — Arch Developer
Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) first.

The page targets **Mono** as the CLR runtime. Many .NET programs use features Mono lacks (P/Invoke, DRM APIs)
and will not yield a usable package — verify before packaging. Combined with Wine (≥ 1.5.6), see
[wine.md](wine.md).

## Rules

- `depends=('mono')` — always.
- `arch=('any')` — always (Mono does not support 64-bit assemblies).
- `options=('!strip')` — always.
- **Library (DLL) used as a dependency** → install into Mono's global assembly cache (GAC).
- Precompiled assembly with a program-debug database (`Foo.dll.pdb`) → convert it: `pdb2mdb Foo.dll`.
- **Executable (EXE)** → install a shell script to `/usr/bin`:

  ```bash
  #!/bin/sh
  exec mono foo.exe "$@"
  ```

### Signed assemblies (GAC only)

GAC installation needs a signed key file; generate one with `sn -k 1024 Foo.snk`, then re-sign an unsigned
assembly: `monodis Foo.dll --output=Foo.il` → `ilasm /dll /key:Foo.snk Foo.il`.

## Sample PKGBUILD (xbuild, unsigned DLL → signed, GAC)

```bash
pkgname=foo
pkgver=1.0
pkgrel=1
pkgdesc="Fantabulous library for .Net"
arch=('any')
url="http://www.foo.bar"
license=('GPL')
depends=('mono')
options=('!strip')
source=("http://www.foo.bar/foobar.tar.gz")
md5sums=('4736ac4f34fd9a41fa0197eac23bbc24')

build() {
    cd foobar

    xbuild Foo.sln

    # if the package is unsigned, do the following:
    cd /bin/x86/Debug
    monodis Foo.dll --output=Foo.il
    sn -k 1024 Foo.snk
    ilasm /dll /key:Foo.snk Foo.il
}

package() {
    cd foobar/bin/x86/Debug

    install -Dm644 Foo.dll "$pkgdir/usr/lib/foobar/Foo.dll"
    install -Dm644 Foo.dll.mdb "$pkgdir/usr/lib/foobar/Foo.dll.mdb"

    # Register assembly into Mono's GAC
    gacutil -i Foo.dll -root "$pkgdir/usr/lib"
}
```

(New packages should use `https://` sources, `sha256sums`, and SPDX `license` identifiers; the sample keeps the
manual's shape for the build steps.)

## Checklist

- [ ] `depends=('mono')`, `arch=('any')`, `options=('!strip')`
- [ ] DLLs for consumption → GAC via `gacutil -i … -root "$pkgdir/usr/lib"` (signed key); `.pdb` converted with `pdb2mdb`
- [ ] EXEs → mono launcher script in `/usr/bin`
- [ ] Verified the program actually runs on Mono before packaging
