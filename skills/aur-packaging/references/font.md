# Font package guidelines

**Source:** [Font package guidelines](https://manual.archlinux.page/package-guidelines/font/) — Arch Developer
Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) first.

## Naming

- TTF fonts: `ttf-fontname`; OTF fonts: `otf-fontname`.
- Variable fonts add the suffix `-variable` (`ttf-fontname-variable`).
- Lowercase. There is no hard rule — naming generally follows upstream (FS#77425).

## Description

`pkgdesc` must contain the word *font* and the type: sans-serif, serif or monospace.

## Architecture

Fonts are architecture-independent: `arch=('any')`.

## Dependencies — none

**Fonts do not depend on anything.** Many older packages list `fontconfig` and `xorg-mkfontscale` in
`depends`; that was needed when install scripts updated the font cache — pacman hooks do it now. Installing
fontconfig/mkfontscale forces caching of *all* fonts on the target system. Do not add them.

## Provides

Many applications rely on the virtual package `ttf-font`. If the font family meets the
[criteria](https://archlinux.org/todo/fix-ttf-font-default-font-setup), add
`provides=('ttf-font')`.

## Source order

1. A code-hosting platform (GitHub/GitLab) or the official website.
2. [github.com/google/fonts](https://github.com/google/fonts) — download individual files, do not clone the
   repository (example: [ttf-roboto-mono](https://gitlab.archlinux.org/archlinux/packaging/packages/ttf-roboto-mono/-/blob/34918d39c7f09abc9ac2f2324fba029c7396e693/PKGBUILD)).
3. Font Squirrel, Font Library, FFonts, 1001 Fonts, DaFont.

Not recommended:

- fonts.google.com — no longer provides stable download URLs (google/fonts#7481).
- FontSpace — checksums change for unknown reasons.

## package() — template (OTF, OFL-1.1-RFN)

```bash
license=('OFL-1.1-RFN')

package() {
    install -Dm644 -t "$pkgdir/usr/share/fonts/$pkgname" "$_name-*$pkgver/*.otf"
    install -Dm644 -t "$pkgdir/usr/share/licenses/$pkgname" "$_name-*/OFL.txt"
}
```

- The SIL Open Font License is technically a custom license: **always install the license file** to
  `/usr/share/licenses/$pkgname/`.
- With many font files, use `$pkgname` for the destination sub-directory instead of the format name.

## Checklist

- [ ] `ttf-`/`otf-` prefix (`-variable` for variable fonts); `pkgdesc` names the font type; `arch=('any')`
- [ ] `depends=()` — no fontconfig, no xorg-mkfontscale
- [ ] `provides=('ttf-font')` only when the criteria are met
- [ ] Source from the approved list (no fonts.google.com, no FontSpace)
- [ ] Font files in `/usr/share/fonts/$pkgname/`, license file under `/usr/share/licenses/$pkgname/`
