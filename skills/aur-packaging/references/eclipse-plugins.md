# Eclipse plugin package guidelines

**Source:** [Eclipse plugin package guidelines](https://manual.archlinux.page/package-guidelines/eclipse-plugins/)
— Arch Developer Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) first.

## Installation location

Since Eclipse 3.4 the preferred structure is **dropins**: every plugin gets its own directory under
`/usr/lib/eclipse/dropins/<pluginname>/eclipse/` containing its own `features/` and `plugins/` — clean
ownership, no conflicts between packages, different library versions can coexist. (Mixing everything directly
into `/usr/lib/eclipse/` still works but is the legacy mess.)

```
/usr/lib/eclipse/dropins/pluginname/eclipse/features/feature1/...
/usr/lib/eclipse/dropins/pluginname/eclipse/plugins/plugin1.jar
/usr/lib/eclipse/dropins/pluginname/eclipse/plugins/plugin2.jar
```

## Naming

`eclipse-<pluginname>` — lets the plugin name be extracted with `${pkgname/eclipse-}` instead of an extra
`_realname` variable.

## Template

Most plugins ship as a zip containing just `features/` and `plugins/`; then only `pkgname` needs changing:

```bash
pkgname=eclipse-mylyn
pkgver=3.0.3
pkgrel=1
pkgdesc="A task-focused interface for Eclipse"
arch=('any')
url="https://eclipse.org/mylyn/"
license=('EPL')
depends=('eclipse')
optdepends=('bugzilla: ticketing support')
source=(https://download.eclipse.org/tools/mylyn/update/mylyn-${pkgver}-e3.4.zip)
sha512sums=('aa6289046df4c254567010b30706cc9cb0a1355e9634adcb2052127030d2640f399caf20fce10e8b4fab5885da29057ab9117af42472bcc1645dcf9881f84236')

prepare() {
    # remove features and plug-ins containing sources
    rm -f features/*.source_*
    rm -f plugins/*.source_*
    # remove gz files
    rm -f plugins/*.pack.gz
}

package() {
    _dest="${pkgdir}/usr/lib/eclipse/dropins/${pkgname/eclipse-}/eclipse"

    # Features
    find features -type f | while read -r _feature ; do
        if [[ "${_feature}" =~ (.*\.jar$) ]] ; then
            install -dm755 "${_dest}/${_feature%*.jar}"
            cd "${_dest}/${_feature/.jar}"
            # extract features (otherwise they are not visible in about dialog)
            jar xf "${srcdir}/${_feature}" || return 1
        else
            install -Dm644 "${_feature}" "${_dest}/${_feature}"
        fi
    done

    # Plugins
    find plugins -type f | while read -r _plugin ; do
        install -Dm644 "${_plugin}" "${_dest}/${_plugin}"
    done
}
```

Details that matter:

- **Feature jars must be extracted** (`jar xf`, part of the JRE) — Eclipse does not detect unextracted
  features in local installs (unlike update sites), and the plugin silently does not appear.
- `jar` extracts only into the current directory — hence the `install -dm755` + `cd` per feature.
- Remove `*.source_*` jars and `*.pack.gz` duplicates in `prepare()`; the `while read` loop guards against
  odd file names.
- The only line usually adjusted is the `cd` into where the archive extracted `features`/`plugins`.

## Troubleshooting

- `eclipse -clean` repairs many plugin problems.
- A plugin not appearing: try a clean `~/.eclipse` (rename the old one) — note this removes user-installed
  Marketplace plugins.

## Checklist

- [ ] `eclipse-` prefix; dropins layout `/usr/lib/eclipse/dropins/<name>/eclipse/{features,plugins}`
- [ ] Feature jars extracted, source/`pack.gz` jars removed, plugins installed as jars
- [ ] `depends=('eclipse')`; `arch=('any')`
