# Go package guidelines

**Source:** [Go package guidelines](https://manual.archlinux.page/package-guidelines/go/) — Arch Developer
Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) first.

## Naming

- `go-modulename` for programs strongly coupled to the Go ecosystem.
- Otherwise the program name only. Entirely lowercase.

## Dependencies

Go modules pin upstream dependencies; packaging relies on them to vendor everything at build time. Runtime
`depends` are therefore rare (anything the binary links dynamically via cgo). `makedepends=('go')`.

### Upstream without go modules

Workaround (file an upstream issue — it makes the build unreproducible because modules resolve at build time):

```bash
url=https://github.com/upstream_user/upstream_project

prepare() {
    cd "$pkgname-$pkgver"
    go mod init "${url#https://}"   # strip https:// from the canonical URL
    go mod tidy
}
```

### Upstream with go modules

Keep the module cache inside the build environment and download it in `prepare()`:

```bash
prepare() {
    cd "$pkgname-$pkgver"
    export GOPATH="${srcdir}"
    go mod download -modcacherw
}
```

`-modcacherw` leaves the module cache writable (default is read-only), which helps when `makepkg` cleans up.

## Flags and build options

Go does **not** pass `CFLAGS`, `LDFLAGS` etc. to its C toolchain, and a typical upstream `Makefile` overwrites
`GOFLAGS`. Hardening must be passed explicitly — either patch the Makefile or bypass it with `go build`:

```bash
export CGO_CPPFLAGS="${CPPFLAGS}"
export CGO_CFLAGS="${CFLAGS}"
export CGO_CXXFLAGS="${CXXFLAGS}"
export CGO_LDFLAGS="${LDFLAGS}"
export GOFLAGS="-buildmode=pie -trimpath -ldflags=-linkmode=external -mod=readonly -modcacherw"

# or define the flags as CLI options
go build \
    -trimpath \
    -buildmode=pie \
    -mod=readonly \
    -modcacherw \
    -ldflags "-linkmode external -extldflags \"${LDFLAGS}\"" \
    .
```

- `-buildmode=pie` — PIE hardening (see [security.md](security.md#pie)).
- `-trimpath` — reproducible builds: no build paths / module paths embedded.
- `-mod=readonly` — never update `go.mod`/`go.sum` during the build. Use `-mod=vendor` when the source ships a
  `vendor/` directory with `modules.txt`.
- `-modcacherw` — writable module cache.
- `-ldflags "-linkmode external …"` — use the system linker so `LDFLAGS` (full RELRO) apply.

It is the packager's job to verify that the flags reach the compiler: **read the Makefile** if there is one.

### Debug packages (`options=(debug)`)

When a debug package is wanted: drop `-trimpath` (source paths must be rewritten in the binary), add
`-compressdwarf=false` to `-ldflags` (tooling cannot read compressed DWARF headers), use
`-linkmode external` (the internal linker embeds no build-id), and set `GOPATH="${srcdir}"` so the sources
can be included:

```bash
export CGO_CPPFLAGS="${CPPFLAGS}"
export CGO_CFLAGS="${CFLAGS}"
export CGO_CXXFLAGS="${CXXFLAGS}"
export CGO_LDFLAGS="${LDFLAGS}"
export GOPATH="${srcdir}"
export GOFLAGS="-buildmode=pie -mod=readonly -modcacherw"

go build -ldflags "-compressdwarf=false -linkmode external" .
```

## Output directory

`...` makes the compiler descend into every sub-package; combine it with an output directory to build all
binaries at once:

```bash
prepare() {
    cd "$pkgname-$pkgver"
    mkdir -p build
}

build() {
    cd "$pkgname-$pkgver"
    go build -o build ./cmd/...
}
```

## Sample PKGBUILD

```bash
pkgname=foo
pkgver=0.0.1
pkgrel=1
pkgdesc='Go PKGBUILD Example'
arch=('x86_64')
url="https://example.org/$pkgname"
license=('GPL')
makedepends=('go')
source=("$url/$pkgname-$pkgver.tar.gz")
sha256sums=('1337deadbeef')

prepare() {
    cd "$pkgname-$pkgver"
    mkdir -p build/
}

build() {
    cd "$pkgname-$pkgver"
    export CGO_CPPFLAGS="${CPPFLAGS}"
    export CGO_CFLAGS="${CFLAGS}"
    export CGO_CXXFLAGS="${CXXFLAGS}"
    export CGO_LDFLAGS="${LDFLAGS}"
    export GOPATH="${srcdir}"
    export GOFLAGS="-buildmode=pie -trimpath -ldflags=-linkmode=external -mod=readonly -modcacherw"
    go build -o build ./cmd/...
}

check() {
    cd "$pkgname-$pkgver"
    go test ./...
}

package() {
    cd "$pkgname-$pkgver"
    install -Dm755 build/$pkgname "$pkgdir"/usr/bin/$pkgname
}
```

Example packages in the official repos: `podman`, `k9s`, `helm`.

## Checklist

- [ ] `makedepends=('go')`; `prepare()` exports `GOPATH="${srcdir}"` and runs `go mod download -modcacherw`
- [ ] `CGO_*FLAGS` exported from the distro flags; `GOFLAGS` has `-buildmode=pie -trimpath -mod=readonly`
- [ ] Makefile (if any) verified not to override `GOFLAGS` — otherwise bypassed or patched
- [ ] `check()` runs `go test ./...`
- [ ] `checksec` on the binary: PIE, full RELRO
