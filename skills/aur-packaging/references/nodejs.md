# Node.js package guidelines

**Source:** [Node.js package guidelines](https://manual.archlinux.page/package-guidelines/nodejs/) — Arch
Developer Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) first.

## Naming

- **Libraries**: `nodejs-<name>`.
- **Standalone applications**: the program name only.
- Define the upstream name once:

  ```bash
  _pkgname=${pkgname#nodejs-}
  ```

## Source

npm has a stable URL scheme:

```bash
source=("https://registry.npmjs.org/$_pkgname/-/$_pkgname-$pkgver.tgz")
```

For scoped or complex specs find the tarball URL with `npm view` (e.g. `npm view @nestjs/cli@10.1.7 dist.tarball`).

## Installing with npm

```bash
makedepends=('npm')
noextract=("$_pkgname-$pkgver.tgz")      # npm consumes the tarball directly

package() {
    npm install -g --prefix "${pkgdir}/usr" "${srcdir}/${_pkgname}-${pkgver}.tgz"
}
```

`noextract` is usual because the tarball is handed to npm as-is.

### Temporary cache

npm downloads dependencies into `~/.npm` by default; keep them inside the build directory:

```bash
npm install --cache "${srcdir}/npm-cache"
```

then continue with the project's own packaging step (`npm run packager` or similar).

### References to `$srcdir` / `$pkgdir`

npm writes `_where` and other underscored properties pointing at the build tree into `package.json` files —
`namcap` reports "Package contains reference to $srcdir/$pkgdir". They are unused; remove them:

```bash
# dependencies: drop the _where attribute
find "$pkgdir" -name package.json -print0 | xargs -r -0 sed -i '/_where/d'

# the package itself: drop every underscored property
local tmppackage="$(mktemp)"
local pkgjson="$pkgdir/usr/lib/node_modules/$_pkgname/package.json"
jq '.|=with_entries(select(.key|test("_.+")|not))' "$pkgjson" > "$tmppackage"
mv "$tmppackage" "$pkgjson"
chmod 644 "$pkgjson"

# man-page attributes also carry $pkgdir paths (man pages of dependencies are not installed anyway)
find "$pkgdir" -type f -name package.json | while read pkgjson; do
    local tmppackage="$(mktemp)"
    jq 'del(.man)' "$pkgjson" > "$tmppackage"
    mv "$tmppackage" "$pkgjson"
    chmod 644 "$pkgjson"
done
```

Add `jq` to `makedepends`. All three techniques are visible in the AUR package `nodejs-readability-cli`.

## Specific Node version for building (nvm)

When the project needs another Node version **to build** (not at runtime):

```bash
makedepends=('npm' 'nvm')

_ensure_local_nvm() {
    # let's be sure we are starting clean
    which nvm >/dev/null 2>&1 && nvm deactivate && nvm unload
    export NVM_DIR="${srcdir}/.nvm"

    # The init script returns 3 if version specified
    # in ./.nvmrc is not (yet) installed in $NVM_DIR
    # but nvm itself still gets loaded ok
    source /usr/share/nvm/init-nvm.sh || [[ $? != 1 ]]
}

prepare() {
    _ensure_local_nvm
    nvm install 14.15.0
}

build() {
    _ensure_local_nvm
    npm install
}
```

Call `_ensure_local_nvm` before every nvm/npm/Node command. A bare `nvm install` reads the version from
`.nvmrc`. Example: the AUR package `insomnia`.

## Electron / bundled apps (supplement)

Not in the manual. Applications that ship a prebuilt Electron bundle or download binaries during `npm install`
are **not built from source** — package the release archive as `name-bin` instead (see
[non-free.md](non-free.md)). Check for `postinstall` scripts that fetch binaries before claiming a source build.

## Checklist

- [ ] `pkgname=nodejs-<name>` for libraries, plain program name for apps; `_pkgname=${pkgname#nodejs-}`
- [ ] `makedepends` has `npm` (+ `jq` when cleaning `package.json`, + `nvm` when a pinned Node is needed)
- [ ] `noextract` lists the `.tgz`; npm cache redirected to `${srcdir}/npm-cache`
- [ ] No `_where` / underscored attributes or `man` entries left in packaged `package.json`
- [ ] Runtime dependencies of the app are inside `/usr/lib/node_modules/<name>/node_modules` or packaged
      separately — nothing is downloaded at install time
