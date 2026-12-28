# Free Pascal package guidelines

**Source:** [Free Pascal package guidelines](https://manual.archlinux.page/package-guidelines/free-pascal/) —
Arch Developer Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) first.

Building for x86_64 requires the `fpc` package.

## Naming

- Native packages: the project name alone.
- Cross-compiling: `fpc32-` prefix when targeting i686 from multilib; `fpc-cpu-system-pkgname` for
  non-Arch-Linux targets.

## Variables

```bash
_unitdir="$(fpc -iSP)-$(fpc -iSO)"    # e.g. x86_64-linux
_fpcver="$(fpc -iV)"
```

## Rules

- `fpc` in `makedepends` (and in `depends` when the runtime needs it).
- **All compiled units** (`*.a`, `*.compiled`, `*.o`, `*.ppu`, `*.res`, `*.rsj`) go under
  `/usr/lib/fpc/$_fpcver/units/$arch-linux` (multilib: `/usr/lib/fpc/$_fpcver/units/i386-linux`).
- `options=(staticlibs)` when installing an import library.

### Cross-compiling

- Add the matching cross-compiler package (`fpc-cpu-system-rtl`) to `depends`.
- `options=('!strip')` for non-Unix targets.
- Units under `/usr/lib/fpc/$_fpcver/units/$_unitdir`.
- `arch=('any')` (multilib: `x86_64`).
- Import libraries → `options=(staticlibs)`.

## Checklist

- [ ] `fpc` in makedepends; unit dir computed from `fpc -iSP`/`fpc -iSO`
- [ ] Units under `/usr/lib/fpc/$_fpcver/units/…`; `staticlibs`/`!strip` per the rules above
- [ ] Cross-packages named `fpc32-*` / `fpc-cpu-system-*` with the right `arch`
