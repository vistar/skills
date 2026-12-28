# Web application package guidelines

**Source:** [Web application package guidelines](https://manual.archlinux.page/package-guidelines/webapp/) — Arch
Developer Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) first. For PHP
libraries see [php.md](php.md); for the unit file hardening see [security.md](security.md#systemd-service-hardening).

A *web application* is server software: PHP/Python/Node/Go code behind a web server or its own daemon. The
package ships the code read-only, plus the system users, writable directories, configuration and a service unit
needed to run it.

## Separate user

**Every web application runs as its own unprivileged user, named `$pkgname`.** The traditional shared `http`
user/group is unsafe — applications could read each other's files. Create the user with `sysusers.d(5)` and own
the writable state with `tmpfiles.d(5)` (`systemd-sysusers(8)`, `systemd-tmpfiles(8)`); pacman's `systemd` hook
runs both when the package is installed.

## Directory structure

Follows the FHS:

| Directory | Role | Owner | Notes |
|---|---|---|---|
| `/usr/share/$pkgname` | **Data directory** — the application files | `root:root` | Read-only for the application user and group `$pkgname`. Symlinks point from here to the directories below. |
| `/etc/$pkgname` | **Configuration** | `root:$pkgname`, mode `0640` | Every file goes into the `backup` array. Files with credentials **must not be readable by anyone but `root` and `$pkgname`**. |
| `/run/$pkgname` | **Runtime directory** (sockets, PID files) | `$pkgname:$pkgname` | `/run` must never be part of a package — create it with tmpfiles. Useful for socket activation. |
| `/var/cache/$pkgname` | **Cache** | `$pkgname:$pkgname` | Symlink (or sub-directory symlinks) into the data directory. |
| `/var/lib/$pkgname` | **Persistent storage** | `$pkgname:$pkgname` | Symlink (or sub-directory symlinks) into the data directory. |

## Skeleton (supplement)

Four small files beside the PKGBUILD:

`$pkgname.sysusers`:

```
u mywebapp - "My Web App daemon" -
```

`$pkgname.tmpfiles`:

```
d /run/mywebapp       0750 mywebapp mywebapp -
d /var/lib/mywebapp   0750 mywebapp mywebapp -
d /var/cache/mywebapp 0750 mywebapp mywebapp -
z /etc/mywebapp       0750 root      mywebapp -
z /etc/mywebapp/config.yml 0640 root mywebapp -
```

(`d` creates a directory, `z` fixes mode/ownership of files that already exist — packages cannot ship files
owned by a user whose UID is assigned at install time. The last field `-` disables automatic cleanup.)

`$pkgname.service`:

```ini
[Unit]
Description=My Web App
After=network.target

[Service]
User=mywebapp
Group=mywebapp
ExecStart=/usr/bin/mywebapp --config /etc/mywebapp/config.yml
RuntimeDirectory=mywebapp
StateDirectory=mywebapp
CacheDirectory=mywebapp
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true
PrivateTmp=true
PrivateDevices=true
ProtectKernelTunables=true
ProtectControlGroups=true
ReadWritePaths=/var/lib/mywebapp /var/cache/mywebapp

[Install]
WantedBy=multi-user.target
```

`RuntimeDirectory=`/`StateDirectory=`/`CacheDirectory=` make systemd create and own those directories itself;
keep the tmpfiles `d` lines only for directories the unit does not cover.

`PKGBUILD` (core parts):

```bash
pkgname=mywebapp
arch=('any')                       # 'x86_64' when the app contains compiled code
backup=('etc/mywebapp/config.yml')
source=("https://github.com/example/mywebapp/archive/refs/tags/v$pkgver.tar.gz")

package() {
    # 1. application code — root-owned, read-only for the service user
    install -Dm755 -d "$pkgdir/usr/share/$pkgname"
    cp -a "$pkgname-$pkgver/." "$pkgdir/usr/share/$pkgname/"
    rm -rf "$pkgdir/usr/share/$pkgname/.git" "$pkgdir/usr/share/$pkgname/tests"

    # 2. configuration (listed in backup)
    install -Dm644 "$pkgname-$pkgver/config.example.yml" "$pkgdir/etc/$pkgname/config.yml"

    # 3. symlinks from the data directory to the writable locations
    ln -s ../../../etc/mywebapp      "$pkgdir/usr/share/$pkgname/config"
    ln -s ../../../var/lib/mywebapp  "$pkgdir/usr/share/$pkgname/data"
    ln -s ../../../var/cache/mywebapp "$pkgdir/usr/share/$pkgname/cache"

    # 4. user, directories, service
    install -Dm644 $pkgname.sysusers "$pkgdir/usr/lib/sysusers.d/$pkgname.conf"
    install -Dm644 $pkgname.tmpfiles "$pkgdir/usr/lib/tmpfiles.d/$pkgname.conf"
    install -Dm644 $pkgname.service  "$pkgdir/usr/lib/systemd/system/$pkgname.service"

    # 5. license
    install -Dm644 "$pkgname-$pkgver/LICENSE" "$pkgdir/usr/share/licenses/$pkgname/LICENSE"
}
```

- `install -Dm644 src dest` creates the parent directories with the right mode (`0755`).
- Do not enable or start the service from the PKGBUILD; that is the administrator's decision. Document the
  setup in an `.install` file or the `.desktop`-free equivalent: a short `post_install` message.
- If the application is run through a web server (PHP behind `php-fpm`), ship the pool/server config under
  `/etc/$pkgname/` and document the vhost in the `post_install` message instead of writing into
  `/etc/nginx/` or `/etc/httpd/`.

## Checklist

- [ ] Dedicated system user `$pkgname` through `usr/lib/sysusers.d/$pkgname.conf`
- [ ] Code in `/usr/share/$pkgname`, `root:root`; nothing writable there
- [ ] Configuration in `/etc/$pkgname`, in `backup`, `0640 root:$pkgname`; credentials not world-readable
- [ ] `/run`, `/var/lib`, `/var/cache` created via tmpfiles or `*Directory=` units — never shipped in the package
- [ ] Systemd unit runs as `$pkgname` with at least the basic hardening directives
- [ ] `namcap` is silent about permissions and about `backup` entries
