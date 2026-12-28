# PHP package guidelines

**Source:** [PHP package guidelines](https://manual.archlinux.page/package-guidelines/php/) — Arch Developer
Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) first. For PHP *web
applications* see [webapp.md](webapp.md).

## Naming

Package names for modules begin with `php-`; the rest is the library name lowercased with words separated by
hyphens (`File iterator` → `php-file-iterator`).

## File placement

PHP packages install into **`/usr/share/php/`**. This path must be on the `include_path` (or inside
`open_basedir`) of the target `php.ini` for applications to include the library files.

## Architecture

PHP packages are usually architecture-independent: `arch=('any')` — except packages containing compiled
extensions (`.so`), which are `arch=('x86_64')`.

## Checklist

- [ ] `php-<lowercase-hyphenated library name>`
- [ ] Files in `/usr/share/php/`; `arch=('any')` unless it ships compiled `.so` extensions
- [ ] Composer-based builds redirect the cache into `$srcdir` (`COMPOSER_CACHE_DIR="$srcdir/composer-cache"`)
      and `php`/`composer` are in `makedepends`
