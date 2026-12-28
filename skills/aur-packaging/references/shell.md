# Shell package guidelines

**Source:** [Shell package guidelines](https://manual.archlinux.page/package-guidelines/shell/) — Arch Developer
Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) first.

## Registering in `/etc/shells`

A shell must appear in `/etc/shells` for users to be able to change to it. Most shell packages ship an
`.install` script:

```bash
post_install() {
    grep -Fqx /bin/shellname /etc/shells || echo /bin/shellname >>/etc/shells
    grep -Fqx /usr/bin/shellname /etc/shells || echo /usr/bin/shellname >>/etc/shells
}

post_upgrade() {
    post_install
}

post_remove() {
    sed -i -r '/^(\/usr)?\/bin\/shellname$/d' etc/shells
}
```

`post_remove` edits `etc/shells` — relative to `$pkgdir`, because at remove time pacman applies it to the
packaged copy.

## Completions

| Shell | Directory | File |
|---|---|---|
| Bash | `/usr/share/bash-completion/completions/` | `binary_name` |
| Elvish | `/usr/share/elvish/lib/` | `binary_name.elv` |
| Fish | `/usr/share/fish/vendor_completions.d/` | `binary_name.fish` |
| Zsh | `/usr/share/zsh/site-functions/` | `_binary_name` |

Nushell has no system-wide completion directory yet (nushell#11337); a package that generates completions can
install them as `/usr/share/nushell/autoload/binary_name.nu` and use `post_install()` to tell users to add a
`use /path/to/file` statement to their configs.

> As a general rule, packages should have neither `depends` nor `optdepends` on shells just because they ship
> completions for them — supplying completions is not a dependency relationship. The exception: when the
> completions do **not** exist in the default shell package but *are* provided by the supplemental collections
> `bash-completion` or `zsh-completions`, add those to `optdepends`.

## Shell functions or modules

| Shell | Directory | File |
|---|---|---|
| Elvish | `/usr/share/elvish/lib/` | `module_name.elv` |
| Fish | `/usr/share/fish/vendor_functions.d/` | `function_name.fish` |
| Zsh | `/usr/share/zsh/site-functions/` | `function_name` |

## Checklist

- [ ] Shell packages maintain `/etc/shells` in the `.install` script (append idempotently, remove on uninstall)
- [ ] Completions installed under the vendor directories of the table, named exactly as shown
- [ ] No `depends`/`optdepends` on a shell merely for completions (except the `bash-completion` /
      `zsh-completions` optdepends case)
- [ ] No cache-rebuild commands in `.install` — completions need none
