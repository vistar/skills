# Security package guidelines

**Source:** [Security package guidelines](https://manual.archlinux.page/package-guidelines/security/) — Arch
Developer Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) first.

For C/C++ projects the compiler and linker can apply hardening options. **Arch Linux enables PIE,
FORTIFY_SOURCE, stack protector, NX and RELRO by default** through `/etc/makepkg.conf` (`CFLAGS`, `LDFLAGS`)
and through GCC built with `--enable-default-pie` / `--enable-default-ssp`. The packager's job is to make sure
those flags actually reach the compiler and are not overridden.

## Review hardening

```bash
checksec --file=/usr/bin/cat        # package: checksec (not installed by default — install it)
```

`namcap` reports some of the issues on this page as well (notably insecure RPATH).

Run it on the binaries of the **built package** without installing:

```bash
bsdtar -xf "$(makepkg --packagelist)" -C "$PWD/_inspect"
checksec --file=_inspect/usr/bin/foo                   # repeat for each ELF binary and library
readelf -lW _inspect/usr/bin/foo | grep -E 'GNU_RELRO|GNU_STACK'   # GNU_STACK must be RW (not RWE)
readelf -dW  _inspect/usr/bin/foo | grep -E 'BIND_NOW|FLAGS'        # BIND_NOW / FLAGS BIND_NOW = full RELRO
readelf -dW  _inspect/usr/bin/foo | grep -E 'RPATH|RUNPATH'         # must print nothing
```

(These `readelf` invocations are a supplement — they work without `checksec`.)

## What each protection means and what to do when it is missing

### RELRO

RELRO makes ELF data sections that the dynamic linker no longer needs read-only before control is handed to the
program, so an attacker cannot overwrite them.

- **Partial RELRO** (`-Wl,-z,relro`): everything except the GOT (`.got.plt`) is read-only.
- **Full RELRO** (`-Wl,-z,relro,-z,now`): all symbols are resolved at load time and the whole GOT is read-only.
  Arch's default `LDFLAGS` contains both.

If a binary reports *partial* RELRO, find out whether the build system ignores `LDFLAGS` or offers a way to pass
them. For Go packages, check whether the build uses `build.go` (a pure-Go Makefile replacement) — it cannot
pass `LDFLAGS`; call `go build` directly. For Haskell it is currently unclear how to get full RELRO.

### Stack canary

A known value is placed between a buffer and the control data on the stack; corrupting it makes the program
abort instead of allowing arbitrary code execution. The `gcc` package enables `-fstack-protector-strong` by
default (`--enable-default-ssp`), so nothing needs to be added — just do not compile with `-fno-stack-protector`.

### NX

Memory regions are marked non-executable, so injected code on the stack or heap cannot run. Enabled by default;
`GNU_STACK` must be `RW`, never `RWE` (`readelf -lW`).

### PIE

Position-independent executables randomize the code location (ASLR for the main binary).

- **C/C++**: default through `gcc` (`--enable-default-pie`).
- **Go** — pass the flags to `go build`:

  ```bash
  export GOFLAGS='-buildmode=pie'
  export CGO_CPPFLAGS="-D_FORTIFY_SOURCE=3"
  export CGO_LDFLAGS="-Wl,-z,relro,-z,now"
  ```

  (See [go.md](go.md#flags-and-build-options) for the full flag set.)
- **Haskell** — pass to `runhaskell Setup.hs configure`:

  ```bash
  --ghc-option='-pie'
  ```

### RPATH / RUNPATH

RPATH/RUNPATH adds library search paths to an ELF object. If it points to a directory an attacker can write to,
a malicious library placed there gets executed (CVE-2006-1566, CVE-2005-4280).

```bash
objdump -x /usr/bin/perl | grep -E 'RPATH|RUNPATH'      # must print nothing
```

The entry is produced by e.g. `-Wl,-rpath -Wl,/usr/local/lib`; `--enable-new-dtags` turns RPATH into RUNPATH.
Fix: strip the rpath flag from the build, or for CMake use `-DCMAKE_SKIP_INSTALL_RPATH=YES` **or**
`-DCMAKE_SKIP_RPATH=YES` (try which one works; do not use both — see [cmake.md](cmake.md)).

### FORTIFY

`_FORTIFY_SOURCE` adds bounds checks to common memory/string functions. It is enabled by the default flags:

```bash
CPPFLAGS="-D_FORTIFY_SOURCE=3"
```

(or `-Wp,-D_FORTIFY_SOURCE=3` inside `CFLAGS` — Arch and Manjaro both put it there). Because it needs
optimization, it only works together with `-O1`/`-O2`; do not lower `CFLAGS` to `-O0`.

## Hardening checklist for compiled code

- Never replace or empty `CFLAGS`/`CXXFLAGS`/`LDFLAGS` inside the PKGBUILD; if a build system ignores them,
  patch the build system or pass them explicitly (CMake honours the environment when `CMAKE_BUILD_TYPE` is
  `None` — see [cmake.md](cmake.md)).
- Never add `-fno-stack-protector`, `-no-pie` or `-Wl,-z,norelro` to work around a build problem; fix the real
  bug or report upstream.
- Go, Rust and other non-GCC toolchains do **not** read `CFLAGS`/`LDFLAGS` — apply the per-language flags from
  [go.md](go.md) and [rust.md](rust.md).
- Check the result with `checksec` before publishing; a `Partial RELRO` or an `RPATH` entry is a bug in the
  package, not a cosmetic warning.

## systemd service hardening

If the package ships a systemd unit that upstream does not provide (you wrote it), add sandboxing directives.
Measure with:

```bash
systemd-analyze security reflector.service
```

Filesystem access:

```ini
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
PrivateDevices=true
ProtectKernelTunables=true
ProtectControlGroups=true
InaccessiblePaths=/etc
```

User:

```ini
NoNewPrivileges=true
```

Memory (not compatible with JIT-based applications):

```ini
MemoryDenyWriteExecute=true
```

System calls:

```ini
LockPersonality=true
SystemCallFilter=@system-service
SystemCallArchitectures=native
```

Network:

```ini
PrivateNetwork=true                 # no network needed at all
RestrictAddressFamilies=AF_UNIX     # or only the families actually used
IPAddressAllow=localhost
IPAddressDeny=any                   # localhost-only
```

Miscellaneous:

```ini
ProtectHostname=true
```

Details: `systemd.exec(5)`, `systemd.resource-control(5)`, `systemd-analyze syscall-filter` (lists syscall
groups). Apply the directives that the service tolerates — start from `PrivateTmp`, `ProtectSystem=strict`,
`ProtectHome`, `NoNewPrivileges` and re-run `systemd-analyze security` to see the exposure score drop.
