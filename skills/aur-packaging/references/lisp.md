# Lisp package guidelines

**Source:** [Lisp package guidelines](https://manual.archlinux.page/package-guidelines/lisp/) — Arch Developer
Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) first.

## Directory structure and naming

- Files go to `/usr/share/common-lisp/source/<lisp package name>` — the **upstream Lisp name**, not the AUR
  package name (example: package `cl-ppcre` is named `cl-ppcre` in AUR and lives in
  `/usr/share/common-lisp/source/cl-ppcre`; `alexandria` is named `cl-alexandria` but lives in
  `/usr/share/common-lisp/source/alexandria`).
- Applies to single-file packages too. Precedent: `libgpg-error` ships its lisp files in
  `/usr/share/common-lisp/source/gpg-error`.

## ASDF

Avoid ASDF-Install for system-wide packages. Use ASDF itself only to compile/load; the central-registry
directory for the `*.asd` symlinks is `/usr/share/common-lisp/systems/`.

Compilation does not work reliably as part of `build()`; it does work at install time through an `.install`
file. Symlink the `*.asd` files with **relative** paths during `package()` so the links survive installation:

```bash
# in package(); $_lispdir=$pkgdir/usr/share/common-lisp
pushd "${_lispdir}/systems"
ln -s ../source/cl-ppcre/cl-ppcre.asd .
ln -s ../source/cl-ppcre/cl-ppcre-test.asd .
popd
```

`.install` file that compiles at install time (adapt the system name):

```
post_install() {
    echo "---> Compiling lisp files <---"

    clisp --silent -norc -x \
        "(load #p\"/usr/share/common-lisp/source/asdf/asdf\") \
        (pushnew #p\"/usr/share/common-lisp/systems/\" asdf:*central-registry* :test #'equal) \
        (asdf:operate 'asdf:compile-op 'cl-ppcre)"

    echo "---> Done compiling lisp files <---"

    cat << EOM

    To load this library, load asdf and then place the following lines
    in your ~/.clisprc.lisp file:

    (push #p"/usr/share/common-lisp/systems/" asdf:*central-registry*)
    (asdf:operate 'asdf:load-op 'cl-ppcre)
EOM
}

post_upgrade() {
    post_install $1
}

pre_remove() {
    rm /usr/share/common-lisp/source/cl-ppcre/{*.fas,*.lib}
}
```

## Implementation independence

- Do **not** make packages specific to one Lisp implementation when the package itself is portable.
- Implementation-independent → `depends=('common-lisp')`.
- Supports some but not all implementations → either no lisp dependency + an `.install` note telling users to
  install a supported one, or the conditional-dependency trick used by the `sbcl` PKGBUILD (hackish).
- ASDF dependencies are awkward: SBCL and CMUCL bundle ASDF, clisp does not (AUR package exists).
- Maintainers of lisp-specific packages for portable libraries are encouraged to merge duplicates across
  implementations.

## Checklist

- [ ] Files under `/usr/share/common-lisp/source/<upstream name>`; relative `*.asd` symlinks in
      `/usr/share/common-lisp/systems/`
- [ ] `depends=('common-lisp')` when implementation-independent; no ASDF-Install
- [ ] Compilation in the `.install` file, not in `build()`; compiled artifacts removed in `pre_remove`
