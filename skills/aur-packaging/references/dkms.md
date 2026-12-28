# DKMS package guidelines

**Source:** [DKMS package guidelines](https://manual.archlinux.page/package-guidelines/dkms/) — Arch Developer
Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) first. For prebuilt
kernel-module packages see [kernel-module.md](kernel-module.md).

## Naming

Append `-dkms` to the package name; keep the upstream name in `_pkgname`/`_pkgbase`
(`_pkgbase="${pkgname%-*}"`).

## Dependencies

- `depends=('dkms')` — mandatory: dkms ships the pacman hooks that rebuild the module on every kernel update.
- **No `linux-headers` or other kernel-header packages** — they are optdepends of `dkms` and every kernel has
  its own headers; adding them is redundant and restrictive.

## Source location

Install the module sources to `/usr/src/$_pkgbase-$pkgver/` (that is, `PACKAGE_NAME=$_pkgbase`,
`PACKAGE_VERSION=$pkgver`). Do **not** build or install the module yourself — the dkms pacman hook runs
`dkms install` (which chains `dkms add` → `dkms build` → `depmod`) and `dkms remove` automatically.

## Patching

Patch sources either directly in the PKGBUILD, or via `dkms.conf`: install patches into
`/usr/src/…/patches/` and list each as `PATCH[<n>]=patch_filename` with n starting at 0 (`DKMS.CONF(8)`).

## Never in an `.install` file

- Do not load/unload modules — leave that to the user (a module may crash the system when loaded).
- Do not call `dkms` — the pacman hook does it.

A message suggesting manual `rmmod`/`modprobe` for immediate use without reboot is fine (see the example).

## Example

`dkms.conf` (installed next to the sources, placeholders substituted in `package()`):

```
PACKAGE_NAME="@_PKGBASE@"
PACKAGE_VERSION="@PKGVER@"
MAKE[0]="make --uname_r=$kernelver"
BUILT_MODULE_NAME[0]="@_PKGBASE@"
DEST_MODULE_LOCATION[0]="/kernel/drivers/misc"
AUTOINSTALL="yes"
```

PKGBUILD core:

```bash
_pkgbase=example
pkgname=example-dkms
pkgver=1
pkgrel=1
pkgdesc="The Example kernel modules (DKMS)"
arch=('x86_64')
license=('GPL2')
depends=('dkms')
conflicts=("${_pkgbase}")
install=${pkgname}.install
source=("${url}/files/tarball.tar.gz"
        'dkms.conf'
        "${pkgname}.conf"
        'linux-3.14.patch')

prepare() {
    cd ${_pkgbase}-${pkgver}
    patch -p1 -i "${srcdir}"/linux-3.14.patch
}

package() {
    # Copy dkms.conf
    install -Dm644 dkms.conf "${pkgdir}"/usr/src/${_pkgbase}-${pkgver}/dkms.conf

    # Set name and version
    sed -e "s/@_PKGBASE@/${_pkgbase}/" \
        -e "s/@PKGVER@/${pkgver}/" \
        -i "${pkgdir}"/usr/src/${_pkgbase}-${pkgver}/dkms.conf

    # Copy sources (including Makefile)
    cp -r ${_pkgbase}/* "${pkgdir}"/usr/src/${_pkgbase}-${pkgver}/

    # Blacklists conflicting module
    install -Dm644 ${pkgname}.conf "${pkgdir}/usr/lib/modprobe.d/${pkgname}.conf"
}
```

`.install` (message only):

```bash
post_install() {
    cat<<EOF

Unload and load kernel modules:

  rmmod example-conflicting-module
  modprobe example

EOF
}

post_upgrade() {
    post_install
}
```

Blacklist for a known-conflicting module, `example-dkms.conf` →
`/usr/lib/modprobe.d/example-dkms.conf`:

```conf
blacklist example-conflicting-module
```

Real-world references: search [`-dkms` in the official repos](https://archlinux.org/packages/?q=-dkms) and
[in the AUR](https://aur.archlinux.org/packages?K=-dkms).

## Checklist

- [ ] `-dkms` suffix; `depends=('dkms')`; no kernel-header depends
- [ ] Sources + substituted `dkms.conf` in `/usr/src/$_pkgbase-$pkgver/`
- [ ] No module build/install/load/unload/dkms calls in the PKGBUILD or `.install`
- [ ] Conflicting native module blacklisted via `/usr/lib/modprobe.d/`
