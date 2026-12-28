# Ruby package guidelines

**Source:** [Ruby package guidelines](https://manual.archlinux.page/package-guidelines/ruby/) — Arch Developer
Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) first.

## Naming

- **Libraries:** `ruby-$_name` (`_name` = upstream project name).
- **Applications:** the project name without the prefix; optionally list `ruby-$_name` in `provides`.

## Build and tests

- Build **from upstream sources** — a transparent chain of trust.
- Run tests with `ruby-rake` or `ruby-rspec` so the package integrates with the existing Ruby packages.
- On update, diff the `.gemspec` / `Gemfile` to spot dependency changes.

## Template

```bash
prepare() {
    cd "${_name}-${pkgver}"

    # update gemspec/Gemfile to allow newer version of the dependencies
    sed --in-place --regexp-extended 's|~>|>=|g' "${_name}.gemspec"
}

build() {
    cd "${_name}-${pkgver}"

    local _gemdir="$(gem env gemdir)"

    gem build "${_name}.gemspec"

    gem install \
        --local \
        --verbose \
        --ignore-dependencies \
        --build-root "tmp_install" \
        "${_name}-${pkgver}.gem"
}

check() {
    cd "${_name}-${pkgver}"

    local _gemdir="$(gem env gemdir)"

    GEM_HOME="tmp_install/${_gemdir}" rake test
}

package() {
    cd "${_name}-${pkgver}"

    cp --archive --verbose tmp_install/* "${pkgdir}"

    install --verbose -D --mode=0644 LICENSE --target-directory "${pkgdir}/usr/share/licenses/${pkgname}"
    install --verbose -D --mode=0644 *.md --target-directory "${pkgdir}/usr/share/doc/${pkgname}"
}
```

Key points: the gem is built and installed into `tmp_install/` inside the source tree (`--build-root`), then
copied wholesale into `$pkgdir` — nothing is installed into the running system. `check()` points `GEM_HOME`
at that staging copy so tests exercise the packaged code.

## Tips

- **Gemspec derives the file list via `git ls-files`** (building from a tarball, not git):

  ```bash
  # we don't build from a git checkout
  sed --in-place --regexp-extended 's|git ls-files|find . -type f -not -path "*/\.git/*"|' "${_name}.gemspec"
  ```

- **Tests run with rspec instead of rake:**

  ```bash
  GEM_HOME="tmp_install/${_gemdir}" rspec
  ```

## Checklist

- [ ] `ruby-$_name` for libraries / plain name for applications
- [ ] `makedepends` has the gems needed to build (ruby-rake / ruby-rspec for tests) and `depends` has `ruby`
      (+ gems used at runtime)
- [ ] `prepare()` loosens pessimistic version constraints (`~>` → `>=`) and replaces `git ls-files` if needed
- [ ] Everything installed via `tmp_install` → `$pkgdir`; LICENSE under `/usr/share/licenses/`
- [ ] Tests run against the staged install (`GEM_HOME=tmp_install/…`)
