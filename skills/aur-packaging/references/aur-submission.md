# AUR submission guidelines

**Source:** [AUR submission guidelines](https://wiki.archlinux.org/title/AUR_submission_guidelines) — ArchWiki,
reviewed 2026-12-24. The Developer Manual only covers how a package must look; these rules cover what may be
uploaded. They apply on top of [general-guidelines.md](general-guidelines.md).

The AUR holds **PKGBUILDs, not binaries**. Everything there is unofficial and unvetted — which is why the rules
below are strict and violating packages may be deleted without warning. If you are unsure about a package after
checking everything, ask for public review first (AUR mailing list, the AUR forum section, IRC) instead of
uploading.

## Rules of submission

1. **Never submit something already in the official binary repositories** — any version, under any
   circumstance. Check with `pacman -Si <name>` / the official package database. Official package out of date →
   flag it; broken or missing a feature → file a bug report.
   *Exception:* a build with extra features or patches gets a **different name** (e.g. `screen-sidebar`) and
   `conflicts=('screen')`.
2. **Check the AUR for duplicates.** Maintained → post your changes as a comment for the maintainer. Orphaned or
   unresponsive maintainer → adopt and update it. Never create a second package.
3. **The package must be useful to more than a few people** — not extremely specialised.
4. **Content must be software or software-related:** executables, configuration files, documentation for
   specific software or for Arch as a whole, media meant to be used directly by software.
5. **It must support `x86_64`.**
6. **No `replaces` unless the package is being renamed** (Ethereal → Wireshark). For an alternative version of
   an existing package use `conflicts` (plus `provides` if other packages need the name). *Why:* `replaces`
   makes pacman swap an installed "offending" package as soon as it is seen during `-Sy`; `conflicts` is only
   evaluated when the package is actually installed — far less invasive.
7. **VCS packages not tied to a specific version get a suffix** — `-git`, `-svn`, `-hg`, `-bzr`
   ([vcs.md](vcs.md)).
8. **Packages that use prebuilt deliverables although sources exist get the `-bin` suffix** (exception: Java).
   See [non-free.md](non-free.md) for `-bin` on non-free software.
9. **The AUR must not contain the binary tarball created by makepkg, nor the file list** — only build recipes.
10. Packages built from source at a specific version get **no suffix**.
11. **Maintainer/contributor header at the very top of the PKGBUILD:**

    ```bash
    # Maintainer: Your Name <address at domain dot tld>
    # Maintainer: Other maintainer's name <address at domain dot tld>
    # Contributor: Previous maintainer's name <address at domain dot tld>
    # Contributor: Original submitter's name <address at domain dot tld>
    ```

    Take over a package → add yourself as `# Maintainer`, move the previous maintainer to `# Contributor`;
    same for the original submitter. Co-maintainers list each other. Disguise the e-mail address against spam.
    Further comment lines are optional.
12. **Add a `LICENSE` and/or `REUSE.toml` to the repository**; licensing your submission under `0BSD` is
    encouraged. A package without a license, or with a different one, cannot be promoted to the official
    repositories.

## Authentication

Write access needs an SSH key pair: public key in *My Account* on the AUR, private key bound to the host.

```
# ~/.ssh/config
Host aur.archlinux.org
    IdentityFile ~/.ssh/aur
    User aur
```

Create a dedicated key so it can be revoked independently: `ssh-keygen -f ~/.ssh/aur`. Several public keys may
be added (one per line). Verify with `ssh -T aur@aur.archlinux.org` (answers with your username).

## Package repositories

The AUR stores one git repository per **pkgbase**.

- **New package** — clone the intended name (an "empty repository" warning is expected):

  ```bash
  git -c init.defaultBranch=master clone ssh://aur@aur.archlinux.org/<pkgbase>.git
  ```

  The repository is *not* empty when `<pkgbase>` matches a previously deleted package — pull and rebase first.
- **Existing local directory**:

  ```bash
  git -c init.defaultBranch=master init
  git remote add aur ssh://aur@aur.archlinux.org/<pkgbase>.git
  git fetch aur
  ```

- **Read-only copy, no SSH key needed** (also `yay -G <pkg>` / `paru -G <pkg>`):

  ```bash
  git clone https://aur.archlinux.org/<pkgbase>.git
  ```

## Publishing

- Commits are authored with your **global git identity** and are practically immutable after pushing — set
  `git config user.name` / `user.email` per repository if you want different credentials there.
- Bump `pkgver` (new upstream release) or `pkgrel` (packaging changes) so users get an upgrade. Do **not** bump
  for cosmetic changes such as typos. Do **not** commit bare `pkgver` bumps for VCS packages.
- Regenerate `.SRCINFO` **every time** PKGBUILD metadata changes (including `pkgver()` output) — otherwise the
  AUR shows a stale version.

```bash
makepkg --printsrcinfo > .SRCINFO
git add PKGBUILD .SRCINFO <new or modified helper files: .install, patches, sysusers/tmpfiles, units>
git commit -m "useful commit message"
git push
```

- If `.SRCINFO` was left out of the last commit, `git commit --amend` — the AUR refuses pushes without it.
- Only the **`master`** branch can be pushed.
- Keep the directory and commits clean with a deny-all `.gitignore` and force-add what belongs:

  ```gitignore
  *
  !.gitignore
  !PKGBUILD
  !.SRCINFO
  !LICENSE
  !*.install
  !*.patch
  !*.service
  !*.timer
  !*.sysusers
  !*.tmpfiles
  !*.conf
  !*.desktop
  ```

- Conventional commit subject (supplement, widely used by AUR maintainers):
  `upgpkg: <pkgbase> <pkgver>-<pkgrel>: <what changed>`.

Never commit: `src/`, `pkg/`, `*.pkg.tar.*`, `*.log`, AUR tarballs (`*.tar.gz` snapshots).

## Maintaining

- Read the comments and incorporate sensible improvements; do not post "updated to x.y" comments on every
  bump — keep the thread for valuable content.
- Do not submit and forget: watch upstream ([nvchecker](https://archlinux.org/packages/?name=nvchecker),
  `nvrs`, `urlwatch`) and fix issues. Stop maintaining → disown in the web interface (all maintainers gone →
  the package becomes orphaned).
- Automated updates are allowed but cannot replace manual review — licenses, dependencies and build processes
  change even in "minor" releases.

## Requests

Filed from the package page → *Package Actions → Submit Request*; the maintainer and the `aur-requests` list
get an e-mail, a Package Maintainer decides.

| Request | Effect |
|---|---|
| **Deletion** | Unlists a pkgbase. Reason and supporting details are mandatory (stating them only in the comments is not enough). The git repository stays clonable afterwards. |
| **Merge** | Deletes a pkgbase and transfers its votes and comments to another pkgbase — use for upstream renames. (Unrelated to `git merge`.) |
| **Orphan** | Disowns a pkgbase, usually after it has been flagged out of date for two weeks (two-week cooldown; automatically accepted after 180 days out of date). Adopting an orphan itself files an adoption request — it is not immediate. |

## AUR metadata API (supplement)

RPC version 5, JSON:

```
https://aur.archlinux.org/rpc/v5/info?arg[]=<pkg1>&arg[]=<pkg2>       # exact names (also POST for long lists)
https://aur.archlinux.org/rpc/v5/search/<term>?by=name-desc           # by=name, name-desc, maintainer, depends, …
```

Result fields: `Name`, `PackageBase`, `Version`, `Description`, `URL`, `Maintainer` (`null` = orphan),
`NumVotes`, `Popularity`, `OutOfDate` (`null` = up to date), `FirstSubmitted`, `LastModified`, `URLPath`.
Rate-limited — `scripts/aur-lookup.sh` wraps it together with the repository check.
