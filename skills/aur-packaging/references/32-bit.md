# 32-bit (lib32) package guidelines

**Source:** [32-bit package guidelines](https://manual.archlinux.page/package-guidelines/32-bit/) — Arch
Developer Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) first.

Legacy 32-bit software built on x86_64 hosts.

## Naming

- Prefix the native package name with `lib32-`.
- `pkgdesc+=" (32-bit)"` to distinguish from the native counterpart.

## Compiler flags

```bash
export CFLAGS+=" -m32"
export CXXFLAGS+=" -m32"
export LDFLAGS+=" -m32"
export PKG_CONFIG_PATH='/usr/lib32/pkgconfig'
```

## File placement

Files must not conflict with the native package and must include architecture-specific pieces. With GNU
Autoconf:

```bash
--program-suffix="-32" \
--lib{exec,}dir=/usr/lib32 \
--includedir=/usr/include/"$pkgbase"32 \
--build=i686-pc-linux-gnu
```

With Meson, pass a cross-file to `arch-meson`:

```bash
arch-meson --cross-file lib32 build
```

## Checklist

- [ ] `lib32-` prefix and `(32-bit)` in pkgdesc; libraries in `/usr/lib32`, headers in
      `/usr/include/<pkg>32`; programs suffixed `-32`
- [ ] `-m32` flags and `PKG_CONFIG_PATH=/usr/lib32/pkgconfig` exported
- [ ] Multilib `[multilib]` repository enabled on the build host for `lib32-*` dependencies
