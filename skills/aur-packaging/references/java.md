# Java package guidelines

**Source:** [Java package guidelines](https://manual.archlinux.page/package-guidelines/java/) — Arch Developer
Manual, reviewed 2026-12-24. Read [general-guidelines.md](general-guidelines.md) first.

Java applications ship a self-contained directory tree (`bin/`, `lib/` full of bundled jars, `conf/`) and a
portable launcher script. Packaging them cleanly means: jars in one place, a small launcher of your own, no
`CLASSPATH`/`PATH` pollution, and no `/etc/profile` snippets.

The AUR treats Java as the exception to the `-bin` rule: packaging upstream's released jar files does **not**
require a `-bin` suffix (see [aur-submission.md](aur-submission.md)).

## Naming

- Generically named **libraries** get the prefix `java-` (`java-foo`).
- Not needed for uniquely named libraries (JUnit), end-user programs (Eclipse), or libraries uniquely
  described by another prefix (`jakarta-commons-collections`, `apache-ant`).
- The prefix is **not** repeated in the directory structure: package `java-foo` owns `/usr/share/java/foo/`.

## Rules

1. **Only jar files** (the program's and its bundled dependencies) go to `/usr/share/java/$pkgname/`. Nothing
   else lives there.
2. **Refactor common or large dependencies into their own packages** when the program does not need a
   specific version of them. Iterate: ship everything bundled first, then split out one dependency at a
   time. Dependencies unpacked *into* the main jar are usually tiny — leave them.
3. **Write the launcher yourself** — `/usr/bin/<program>`, from scratch, not upstream's script. Drop code
   that probes for `JAVA_HOME` or special environments (Cygwin): Arch uses `archlinux-java` to manage
   `/usr/bin/java`, not `JAVA_HOME`. Libraries need no launcher.

   ```bash
   #!/bin/sh
   exec /usr/bin/java -jar "/usr/share/java/${pkgname}/${pkgname}.jar" "$@"
   ```

   or, for a main class:

   ```bash
   #!/bin/sh
   exec /usr/bin/java "/usr/share/java/${pkgname}/myprogramclassname" "$@"
   ```

4. **Class path through `-cp`**, never the environment — unless the application uses `CLASSPATH` as a plugin
   mechanism. Include the package's jars and those of refactored dependencies:

   ```bash
   for name in /usr/share/java/${pkgname}/*.jar ; do
       CP="$CP:$name"
   done
   CP="$CP:/usr/share/java/dep1/dep1.jar"
   exec /usr/bin/java -cp "$CP" "${pkgname}.java.MainClass" "$@"
   ```

5. **`chmod 755` the launcher** (`install -Dm755`).
6. **Other files** go to `/usr/share/$pkgname/`; point the program at it through a variable in the launcher
   (`MYPROJECT_HOME`). `/usr` may be read-only: anything the application writes belongs in `/etc`, `/var`
   or the user's home instead.
7. **Escape hatch:** when the above would need serious work (bundled JRE, patched dependencies), install the
   application the way it wants and put the result under `/opt/$pkgname`.

### Multiple implementations of an API

A package that only ships a common API implementation (e.g. a JDBC driver) installs it to
`/usr/share/java/apiname`, where applications let users pick implementations. A jar that is merely *part of
an application* stays in that application's directory.

### Example layout for the hypothetical `java-foo`

```
/usr/share/java/foo/foo.jar
/usr/share/java/foo/bar.jar        (bundled dependency)
/usr/share/foo/*.*                 (general files)
/usr/bin/foo                       (launcher script)
```

### Dependencies

| The package… | depends |
|---|---|
| runs Java software | `java-runtime` |
| compiles Java source | `java-environment` |

## Maven / Gradle builds (supplement)

Not in the manual. A source build with `makedepends=(maven)` or `gradle` downloads the whole dependency tree
during `build()` and stores it under `$HOME/.m2`/`~/.gradle` — redirect those caches into `$srcdir`
(`-Dmaven.repo.local="$srcdir/.m2"`, `GRADLE_USER_HOME="$srcdir/.gradle"`), add `java-environment` and the
matching build tool to `makedepends`, and expect the build to be unreproducible (dependencies resolve at
build time). For the AUR, packaging the released jars is the common and accepted alternative.

## Checklist

- [ ] `java-` prefix only for generically named libraries; directory names without the prefix
- [ ] Jars only in `/usr/share/java/$pkgname/`; data in `/usr/share/$pkgname/`
- [ ] Own launcher in `/usr/bin` (`0755`), no `JAVA_HOME` logic, class path via `-cp`
- [ ] `depends=('java-runtime')` or `('java-environment')`; nothing written under `/usr` at run time
- [ ] `/opt/$pkgname` only when bundling (JRE, patched deps) leaves no other option
