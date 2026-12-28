# Kernel module package guidelines

**Source:** [Kernel module package guidelines](https://manual.archlinux.page/package-guidelines/kernel-module/)
— Arch Developer Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) first.
For out-of-tree modules built against every installed kernel, prefer DKMS: [dkms.md](dkms.md).

## Separate modules from supporting files

Users may run several kernels; modules for different kernels coexist in different directories, but supporting
files must exist once. One package containing both would make installing modules for a second kernel hit
pacman file conflicts. The convention (NVIDIA as the example):

- `<module>` — only the kernel modules, built for the vanilla kernel.
- `<module>-utils` — the supporting files/utilities.
- `<module>` `depends=('linux' '<module>-utils')` — depends on the kernel explicitly.
- A module for another kernel (e.g. `linux-mm`) gets its own package `<module>-mm`, which `provides` the base
  module package and also depends on `<module>-utils`.

```bash
depends=('linux' 'nvidia-utils')
```

## File placement

A module meant to override an existing same-named module goes to
`/lib/modules/<kernel-version>/updates/` — `depmod` gives precedence to modules there.

## Checklist

- [ ] Modules and utils split into separate packages; module package depends on the kernel + utils
- [ ] Additional-kernel variants `provides` the base module package
- [ ] Override modules installed under `/lib/modules/<ver>/updates/`
- [ ] If the module must build for *any* kernel automatically, use DKMS instead ([dkms.md](dkms.md))
