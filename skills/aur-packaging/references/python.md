# Python package guidelines

**Source:** [Python package guidelines](https://manual.archlinux.page/package-guidelines/python/) — Arch Developer
Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) first.

## Naming

- Python 3 **library modules**: `python-modulename`.
- Use the prefix also for programs **strongly coupled to the Python ecosystem** (pip, tox, …).
- Any other application: the program name only.
- Always entirely lowercase.

```bash
_name=${pkgname#python-}     # upstream distribution name, used in URLs and directory names
```

## Architecture

A package with C extensions is architecture-dependent (`arch=('x86_64')`); otherwise `arch=('any')`. Setuptools
projects declare extensions with `ext_modules` in `setup.py`; a `pyproject.toml` build backend may also compile
extensions — check the built wheel for `.so` files when unsure.

## Source

Per [RFC 0020](https://rfc.archlinux.page/0020-sources-for-python-packaging/) the default is the **upstream
source tarball** (GitHub/GitLab release), not the PyPI sdist. The `files.pythonhosted.org` URLs printed on the
PyPI web site contain an unpredictable hash and cannot be used. When upstream offers nothing else, PyPI has a
stable scheme:

```bash
# sdist
https://files.pythonhosted.org/packages/source/${_name::1}/${_name//-/_}/${_name//-/_}-$pkgver.tar.gz

# pure-Python wheel (py2.py3 / py3)
https://files.pythonhosted.org/packages/py2.py3/${_name::1}/$_name/${_name//-/_}-$pkgver-py2.py3-none-any.whl
https://files.pythonhosted.org/packages/py3/${_name::1}/$_name/${_name//-/_}-$pkgver-py3-none-any.whl

# architecture-specific wheel (arch-specific source array)
source_x86_64=("https://files.pythonhosted.org/packages/$_py/${_name::1}/$_name/${_name//-/_}-$pkgver-$_py-${_py}m-manylinux1_x86_64.whl")
```

The distribution name may contain dashes; in a wheel **file name** they become underscores.

## Dependencies

- **Runtime dependencies from the package metadata must be listed in `depends`** (`python-<dist>` with the
  distribution name lowercased and `_`/`.` replaced by `-`), otherwise they are not installed. Read them from
  `pyproject.toml` `[project] dependencies` / `[tool.poetry.dependencies]` / `setup.py` `install_requires`.
- `makedepends`: `python-build`, `python-installer`, plus the **build backend** declared in
  `pyproject.toml` `[build-system] build-backend` (all repo backends are in the `python-build-backend` group):

  | `build-backend` | makedepends |
  |---|---|
  | `setuptools.*` (or no `[build-system]` table) | `python-setuptools` (+ `python-wheel`) |
  | `hatchling.*` | `python-hatchling` |
  | `flit.*` | `python-flit-core` |
  | `poetry.*` / `poetry.core.*` | `python-poetry-core` |
  | `pdm.backend` | `python-pdm-backend` |
  | `mesonpy` | `meson-python` (and `meson`) |
  | `maturin` | `python-maturin` (+ `rust`) |

  Anything listed in `[build-system] requires` beyond the backend itself goes to `makedepends` too, because the
  build runs with `--no-isolation`.
- `checkdepends`: test runners only (`python-pytest`, `python-pytest-*` plugins that tests need to *run*) —
  no linting, coverage or type-checking plugins.

## Installation

### Standards based (PEP 517) — preferred

Build a wheel with `python-build`, install it with `python-installer`:

```bash
makedepends=(python-build python-installer python-wheel)

build() {
    cd $_name-$pkgver
    python -m build --wheel --no-isolation
}

package() {
    cd $_name-$pkgver
    python -m installer --destdir="$pkgdir" dist/*.whl
}
```

- `--wheel`: build only the wheel, no sdist.
- `--no-isolation`: build against what is installed on the system (including the `depends`), not in a private
  venv — this is what makes system packaging coherent.
- `--destdir="$pkgdir"`: install into the fake root; without it the installer tries to write to `/usr` and
  fails with a permission error.
- `--compile-bytecode` / `--no-compile-bytecode` exist, but the default is sensible.

When upstream derives the version from git (`python-flit-core`, `python-hatch-vcs`, `python-setuptools-scm`,
`python-pbr`, `python-pdm-backend`), export the matching variable **before building the wheel**:

```bash
export SETUPTOOLS_SCM_PRETEND_VERSION=$pkgver   # flit-core, hatch-vcs, setuptools-scm
export PBR_VERSION=$pkgver                       # pbr
export PDM_BUILD_SCM_VERSION=$pkgver             # pdm-backend
```

A typical failure without it is
`LookupError: setuptools-scm was unable to detect version for ... Make sure you're either building from a fully intact git repository or PyPI tarballs`.

Reproducibility with `meson-python`: it randomises folder names; pin the build directory:

```bash
python -m build --wheel --no-isolation -Cbuild-dir=build
```

**Wheels in `source`** (skipping `build()`) are discouraged: use only when upstream ships **only** wheels.

### setuptools / distutils — legacy fallback

If there is no `pyproject.toml` or no `[build-system]` table, prefer the PEP 517 route above **with
`python-setuptools` added to `makedepends`**. Python ≥ 3.12 has no `distutils`, so `setup.py`-only projects
need `python-setuptools` in any case. Only when that fails:

```bash
makedepends=('python-setuptools')

build() {
    cd $_name-$pkgver
    python setup.py build
}

package() {
    cd $_name-$pkgver
    python setup.py install --root="$pkgdir" --optimize=1
}
```

- `--root="$pkgdir"` works like `--destdir`.
- `--optimize=1` compiles `*.opt-1.pyc` so pacman tracks the bytecode instead of Python creating it on the host.
- `--skip-build` avoids re-running the build in `package()`.

Expect `SetuptoolsDeprecationWarning: setup.py install is deprecated.` with this route — that is the signal to
try harder on the PEP 517 route.

## Check

- **Do not run tests with `tox`** — it downloads repeatable configurations from PyPI and does not test the
  version that will be installed, which defeats the purpose of `check()`.
- **Do not add pytest plugins for linting, coverage or type checking** to `checkdepends`; they make
  bootstrapping harder and do not test functionality.
- Use absolute paths when setting `PYTHONPATH`; relative paths lead to non-obvious errors.

```bash
check() {
    cd $_name-$pkgver
    python -m unittest discover -v .   # builtin unittest
    # pytest
    # nosetests
}
```

With a compiled C extension the tests must find the freshly built extension:

```bash
check() {
    cd $_name-$pkgver
    local python_version=$(python -c 'import sys; print("".join(map(str, sys.version_info[:2])))')

    PYTHONPATH="$PWD/build/lib.linux-$CARCH-cpython-$python_version" pytest
}
```

Disable project-specific pytest options (coverage, lint plugins) from the command line rather than patching
config files:

```bash
pytest -o addopts=""
```

Some packages only pass when installed — do that in a throwaway venv:

```bash
python -m venv --system-site-packages test-env
test-env/bin/python -m installer dist/*.whl
test-env/bin/python -P -m pytest
```

## Tips

- Never hardcode the Python version or `site-packages` path:

  ```bash
  local python_version=$(python -c 'import sys; print(".".join(map(str, sys.version_info[:2])))')
  local site_packages=$(python -c "import site; print(site.getsitepackages()[0])")
  ```

- A directory named `tests/` directly under `site-packages/` is a packaging bug upstream (it collides between
  packages) — remove it in `package()` and file an upstream issue.
- For `python-…-git` VCS packages run `git -C "${srcdir}/${pkgname}" clean -dfx` in `prepare()` to drop stale
  wheels and build artifacts.
- Command-line tools installed by the wheel land in `$pkgdir/usr/bin` with shebang `#!/usr/bin/python`; add
  `python` to `depends` (it is usually implied by the `python-*` deps but must be explicit).

## Checklist

- [ ] `pkgname=python-<lowercase module>` (or program name for standalone apps), `_name=${pkgname#python-}`
- [ ] Source is an upstream tarball with a stable URL (or the `files.pythonhosted.org` scheme)
- [ ] `makedepends` has `python-build python-installer` **and the build backend**
- [ ] Every runtime requirement from upstream metadata is in `depends` as `python-<…>`
- [ ] `arch` is `x86_64` if the wheel contains `.so` files, else `any`
- [ ] `check()` runs pytest/unittest directly, with `-o addopts=""`, no `tox`
- [ ] No `tests/` directory installed under `site-packages`, no empty `*.dist-info` leftovers outside
- [ ] `namcap` does not report missing `python-*` dependencies
