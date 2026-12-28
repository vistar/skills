# Rust package guidelines

**Source:** [Rust package guidelines](https://manual.archlinux.page/package-guidelines/rust/) — Arch Developer
Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) first.

## Naming

- The package name is **almost always the name of the generated binary**; for several binaries, the upstream
  crate name. Entirely lowercase.
- **Library crates are not packaged** — only crates that produce binaries.

## Source

Prefer upstream tarballs / GitHub release archives (they include tests, license files and assets). When only
crates.io exists:

```bash
source=("$pkgname-$pkgver.tar.gz::https://static.crates.io/crates/$pkgname/$pkgname-$pkgver.crate")
```

## Dependencies

- Most crates link only Rust libraries statically, so `depends` is short — usually just what the binary links
  dynamically (`glibc`, `gcc-libs`) plus any system library the build looks for (use `namcap` / `readelf -d`).
- Build tool: `makedepends=(cargo)` (provided by `rust` or by `rustup`). For a nightly-only project:
  `makedepends=(cargo-nightly)`.

## prepare() — fetch offline

Download everything up front so `build()`, `check()` run offline and reproducibly:

```bash
prepare() {
    export RUSTUP_TOOLCHAIN=stable
    cargo fetch --locked --target host-tuple
}
```

- `RUSTUP_TOOLCHAIN=stable` pins the toolchain when the user has rustup and a non-default default (set it to
  `nightly` when upstream requires nightly). Not needed when upstream ships `rust-toolchain(.toml)`.
- `--locked` — strictly follow `Cargo.lock` (reproducibility).
- `--target host-tuple` — fetch only the dependencies for the host target.

If upstream does not keep `Cargo.lock` in sync with `Cargo.toml`, run `cargo update` before `cargo fetch` (the
build is then not fully reproducible).

## build(), check(), package()

```bash
build() {
    export RUSTUP_TOOLCHAIN=stable
    export CARGO_TARGET_DIR=target
    cargo build --frozen --release --all-features
}

check() {
    export RUSTUP_TOOLCHAIN=stable
    cargo test --frozen --all-features
}

package() {
    install -Dm0755 -t "$pkgdir/usr/bin/" "target/release/$pkgname"
    install -Dm644 LICENSE "$pkgdir/usr/share/licenses/$pkgname/LICENSE"   # when upstream ships one
}
```

- `--frozen` (= `--locked --offline`): never touch the network, use exactly `Cargo.lock`.
- `--all-features`, or `--features a,b` for a subset.
- `CARGO_TARGET_DIR=target` and `RUSTUP_TOOLCHAIN` neutralise user settings outside a chroot (AUR users).
- For a **cargo workspace** (a `[workspace]` section in the root `Cargo.toml`) add `--workspace` to
  `cargo test`.
- Do **not** test with `--release`: optimisations disable overflow checks and `debug_assert!`, so fewer problems
  are caught.
- Several binaries:

  ```bash
  package() {
      find target/release \
          -maxdepth 1 \
          -executable \
          -type f \
          -exec install -Dm0755 -t "$pkgdir/usr/bin/" {} +
  }
  ```

### LTO link failures (GCC)

If linking fails because of LTO:

- the crate bundles C/C++ libraries → unbundle them first (see below);
- cross-language crates that link no native libs (e.g. `ring`) → `options=(!lto)`;
- mixed Rust/C/C++ project → `options=(!lto)`.

`!lto` only affects intermediate C/C++ objects; the final binary still gets Rust's own LTO.

### `cargo install` — only when the crate must install extra files

`cargo install` always rebuilds, so `build()` is dropped; `prepare()` still fetches:

```bash
package() {
    export RUSTUP_TOOLCHAIN=stable
    cargo install --no-track --frozen --all-features --root "$pkgdir/usr/" --path .
}
```

`--no-track` is mandatory — otherwise `/usr/.crates.toml` and `/usr/.crates2.json` are created.

## Unbundling C/C++ libraries

Crates that link a native library follow the `-sys` naming convention. Start with the dependency tree:

```bash
cargo tree --all-features | less
```

| Crate | Arch dependency | How to use the system library |
|---|---|---|
| `jemalloc-sys` | `jemalloc` | `export JEMALLOC_OVERRIDE=/usr/lib/libjemalloc.so` and `export CARGO_FEATURE_UNPREFIXED_MALLOC_ON_SUPPORTED_PLATFORMS=1` |
| `lcms2-sys` | `lcms2` | `export LCMS2_LIB_DIR=/usr/lib` |
| `libgit2-sys` | `libgit2` | `export LIBGIT2_NO_VENDOR=1` |
| `libsqlite3-sys` | `sqlite` | `export LIBSQLITE3_SYS_USE_PKG_CONFIG=1` |
| `libssh2-sys` | `libssh2` | `export LIBSSH2_SYS_USE_PKG_CONFIG=1` |
| `openssl-sys` | `openssl` | `export OPENSSL_NO_VENDOR=1` |
| `zstd-sys` | `zstd` | `export ZSTD_SYS_USE_PKG_CONFIG=1` |

For other `-sys` crates: inspect the crate's `Cargo.toml` for features forcing static linking (if a reverse
dependency enables them, you are out of luck), then its `build.rs` for the environment variables controlling the
build flow. Put the `export` lines at the top of `prepare()`/`build()` and add the library to `depends`.

## Complete template

```bash
# Maintainer: Firstname Lastname <email@example.org>

pkgname=
pkgver=
pkgrel=1
pkgdesc=''
url=''
license=()
makedepends=('cargo')
depends=()
arch=('x86_64')
source=()
b2sums=()

prepare() {
    export RUSTUP_TOOLCHAIN=stable
    cargo fetch --locked --target host-tuple
}

build() {
    export RUSTUP_TOOLCHAIN=stable
    export CARGO_TARGET_DIR=target
    cargo build --frozen --release --all-features
}

check() {
    export RUSTUP_TOOLCHAIN=stable
    cargo test --frozen --all-features
}

package() {
    install -Dm0755 -t "$pkgdir/usr/bin/" "target/release/$pkgname"
    # for custom license, e.g. MIT
    # install -Dm644 LICENSE "${pkgdir}/usr/share/licenses/${pkgname}/LICENSE"
}
```

(The manual's template lists `i686 x86_64 armv6h armv7h`; for the AUR use `arch=('x86_64')` unless the package
is truly `any`.)

Reference packages in the official repos: `cbindgen`, `ripgrep` ("Package Actions → Source Files").

## Checklist

- [ ] `pkgname` = binary name, lowercase; it is a binary crate, not a library
- [ ] `makedepends=(cargo)`; `depends` lists every dynamically linked system library (`namcap` confirms)
- [ ] `prepare()` runs `cargo fetch --locked`; `build()`/`check()` use `--frozen`
- [ ] `RUSTUP_TOOLCHAIN=stable` and `CARGO_TARGET_DIR=target` exported in every function that runs cargo
- [ ] `check()` runs `cargo test` (debug profile, `--workspace` if needed)
- [ ] No `-sys` crate vendors a library that Arch ships; no `/usr/.crates*` files
- [ ] `options=(!lto)` only where LTO demonstrably breaks the link
