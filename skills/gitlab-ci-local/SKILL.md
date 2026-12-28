---
name: gitlab-ci-local
description: >-
  Test and debug a GitLab CI pipeline locally with gitlab-ci-local instead of pushing and
  waiting: validate .gitlab-ci.yml (YAML, includes, schema), list which jobs a branch, tag or
  merge-request pipeline would run and why, and run jobs in a Docker sandbox where ssh is
  stubbed. Works for any repository and any stack. Use whenever the user mentions
  gitlab-ci-local or wants to check, test, lint, dry-run or debug .gitlab-ci.yml or a pipeline
  locally, asks "will this job run", "why did this job (not) run", "what does the deploy job
  do on the server", or wants CI results without pushing - even when they never name the
  tool. Also for Russian requests: "проверь пайплайн", "протестируй .gitlab-ci.yml до пуша",
  "запустится ли джоба", "почему джоба не запустилась", "прогони джобу локально", "что джоба
  сделает на сервере".
---

# Local GitLab CI testing with gitlab-ci-local

`gitlab-ci-local` runs `.gitlab-ci.yml` on this machine. Three uses: prove the config parses before a push, show which jobs a pipeline would contain and why, and run a job's script without reaching a real server. Everything here was verified with gitlab-ci-local 4.76.1; after an upgrade, skim `gitlab-ci-local --help` before trusting a flag.

Needs `gitlab-ci-local` on the PATH, and a running Docker for sections 3–4. Work from the root of the repository that holds `.gitlab-ci.yml`.

The two scripts are in `scripts/` next to this file. Below, `<skill-dir>` is that directory by absolute path: the base directory of this skill.

## Jobs run on the host unless you use the sandbox

gitlab-ci-local executes a job without `image:` through the shell executor, **directly on this machine**, as the current user, with its SSH agent, keys and `~/.ssh`. (A job started with no flags reports the host's `uid` and `HOME`.) So `gitlab-ci-local <job>` for a job that deploys is a real deploy from this computer, on whatever host the pipeline's variables name.

- `--list`, `--list-all`, `--list-json`, `--list-csv*` and `--preview` only parse the config. Use them freely. That answers "is the config valid, what will run after a push", unless an automatic job deploys (it starts `on_success` in the `--list` table) or the user asks whether the jobs work: then add a sandbox run of the automatic jobs (`gcl-sandbox.sh` with no job name, section 3; read its network bullet first).
- To run a job, use the sandbox script of section 3 and nothing else. No bare `gitlab-ci-local <job>`, no `--force-shell-executor`.
- `ssh`, `scp`, `sftp` and `rsync` never run for real in the sandbox: a stub prints what would have been sent. When the user wants a job to actually reach a server from this machine, that is a deploy, not a test: show what it would do and leave the run to GitLab.

Without Docker, do sections 1–2 and say that the job was not run. Running it on the host is not a fallback.

## 1. Check the config and list the jobs

```sh
gitlab-ci-local --list       # jobs in the pipeline for the current branch
gitlab-ci-local --list-all   # plus the jobs that rules exclude, shown as never
```

Exit code 0 with a table means the YAML parses, every `include:` resolved and the JSON schema validates. On an error the tool stops before listing; see Troubleshooting. The schema check reports misspelt keys, with one exception: `scrpt:` instead of `script:`.

Templates (`include: template:`) are fetched from gitlab.com at HEAD, not from the project's GitLab version, and cached in `.gitlab-ci-local/includes/`. Add `--fetch-includes` when a template looks stale.

Listings and previews also take input from this machine, and evaluate rules with it: two variable files, `.gitlab-ci-local-variables.yml` in the project and `~/.gitlab-ci-local/variables.yml`; two option files, `.gitlab-ci-local-env` in the project and `~/.gitlab-ci-local/.env`, where a line `VARIABLE=<NAME>=<value>` adds a variable and any other line an option; and `GCL_…` variables in the shell, where `GCL_VARIABLE_<NAME>` is a variable and the other names options. When any of them is present, rules were evaluated with its values rather than GitLab's: say so. To list without the two files of the home directory and the project's variable file, add `--home <empty directory> --variables-file /dev/null`; the project's `.gitlab-ci-local-env` and the `GCL_…` variables stay in effect.

The tool reads the working copy. If `git status` lists `.gitlab-ci.yml` or a file it includes, the check covers uncommitted edits that a push would not carry; say so. An include file that was never `git add`ed makes the listing fail: the tool finds local includes among the files git knows. In GitLab, an open merge request for the branch adds a merge-request pipeline next to the branch pipeline; the local listing always shows the branch pipeline alone, so simulate the other one with the merge-request row in section 2. Whether one exists is visible in GitLab.

`--list` also writes the merged configuration to `.gitlab-ci-local/expanded-gitlab-ci.yml`: includes inlined, `extends` and YAML anchors resolved, inherited `before_script` applied, plus the hidden jobs and the `include:` list. Read it when a job should do something and does not. One job:

```sh
awk -v job='<job name>' 'p && /^[^ ]/ { exit } $0 == job ":" { p = 1 } p' .gitlab-ci-local/expanded-gitlab-ci.yml
```

## 2. Explain and simulate rules

`gitlab-ci-local --list-json` (pipe it through `jq` when available) prints each job with its `rules`, in order. The first rule that matches decides; it gives `on_success` unless it says otherwise. To explain why a job is in or out, find that rule and the variable values behind it. `--list-json` prints the rules as written and does not mark which one matched; the values are in the `variables:` block of the merged configuration and in the included files.

To ask "what if", change what the pipeline sees and list again. Use `--list-all`, so the jobs that drop out stay visible as `never`.

| Pipeline to simulate | Add to `gitlab-ci-local --list-all` |
|---|---|
| push to another branch | `--variable CI_COMMIT_BRANCH=<branch> --variable CI_COMMIT_REF_NAME=<branch> --ignore-predefined-vars CI_COMMIT_BRANCH,CI_COMMIT_REF_NAME` |
| tag | `--variable CI_COMMIT_TAG=<tag> --variable CI_COMMIT_REF_NAME=<tag> --unset-variable CI_COMMIT_BRANCH --ignore-predefined-vars CI_COMMIT_TAG,CI_COMMIT_REF_NAME` |
| merge request | `--variable CI_PIPELINE_SOURCE=merge_request_event --unset-variable CI_COMMIT_BRANCH --ignore-predefined-vars CI_PIPELINE_SOURCE` |
| another source, e.g. schedule | `--variable CI_PIPELINE_SOURCE=schedule --ignore-predefined-vars CI_PIPELINE_SOURCE` |
| a changed CI/CD variable | `--variable <NAME>=<value>` |
| a missing variable | `--unset-variable <NAME>` |

An override changes that variable only: with `CI_COMMIT_BRANCH=main` a job still sees the real branch in `CI_COMMIT_REF_NAME` and `CI_COMMIT_REF_SLUG`. A merge-request pipeline has no `CI_COMMIT_BRANCH`, which is why that row unsets it. `--ignore-predefined-vars` takes a comma-separated list and only hides the "Avoid overriding predefined variables" warning.

## 3. Run a job in the sandbox

```sh
<skill-dir>/scripts/gcl-sandbox.sh ['<job>' …] [option …]
```

Call it from the project root, one run at a time (the tool keeps a single state directory); it finds its second script next to itself. It forwards job names and these options only: `--variable`, `--unset-variable`, `--ignore-predefined-vars`, `--stage`, `--manual`. Any other option is refused with exit code 2, because in gitlab-ci-local a later option overrides the sandbox flags: `--shell-executor-no-image` after them starts the job on the host.

```sh
<skill-dir>/scripts/gcl-sandbox.sh 'Job name'                                     # one job
<skill-dir>/scripts/gcl-sandbox.sh --stage build                                  # the automatic jobs of one stage
<skill-dir>/scripts/gcl-sandbox.sh                                                # what a push to the current branch would start
<skill-dir>/scripts/gcl-sandbox.sh 'Job name' --variable DEPLOY_HOST=example.com   # with a test value
```

Name the jobs you want. A named job runs whatever its rules say, `manual` or `never` alike; `--stage` cannot be combined with job names. With no job name the script runs what a push to the current branch would start: the automatic jobs, not the manual ones. `--manual '<job>'` (it can be repeated) on its own runs the automatic jobs plus those jobs; with `--stage`, only the targets of that stage count.

Reading the result:

- Exit code 0: the run passed. A `WARN` row in the summary is a job that did not pass cleanly: with `pre_script` under it, the job failed (`allow_failure: true`); with `after_script`, the job passed but its `after_script:` failed. Say what the row means. Exit code 1: a job failed (its name and last lines are repeated after `FAIL`) or the tool stopped before running one (its message is the last line). Exit code 2: the script refused; its message says why.
- A failed job does not stop the run. A job waits for its `needs:` chain, or, without `needs:`, for the earlier stages; `when: on_success` is skipped if one of them failed, `when: on_failure` starts only if one of them failed, and the rest start either way. A failure with `allow_failure: true` counts as none. So a `when: on_failure` job that nothing failed for never starts, and the jobs of later stages that have no `needs:` wait for it: the run exits 0, and those jobs get no row in the summary. To see a job of a stage that did not run, name it; a named `when: on_failure` job still does not start.
- The `gcl-sandbox:` line on stderr names what was used: executor, image, stubs, network mode, `variable files: none`. Quote it when you report what was run.
- Logs in `.gitlab-ci-local/output/`, artifacts of jobs that produced some in `.gitlab-ci-local/artifacts/`, one entry per job. File names derive from the job name (`My Job` becomes `MyIAJob.<hash>.log`); list the directory instead of guessing.

The job runs as root in a container that holds the files tracked by git and nothing else: every ignored or untracked path is missing, as on a fresh runner. A job that needs them has to install them itself. The working tree is not touched, except by a job that sets `gclArtifactsToSource: true`: that one copies its artifacts into the checkout.

What the sandbox changes compared with a GitLab runner:

- `ssh`, `scp`, `sftp` and `rsync` are replaced by a stub in `/usr/bin`, `/usr/local/bin` and `/bin`, where the PATH of nearly every image leads (section 4 shows what it prints). A job that needs `rsync` for local copies cannot do it here.
- It hands over no host credentials. `SSH_AUTH_SOCK` is `/dev/null`. The tool gets an empty home directory, so `~/.gitlab-ci-local/` is not read, and neither is the project's `.gitlab-ci-local-variables.yml` (switched off with `--variables-file /dev/null`) or `.gitlab-ci-local-env` (the script refuses to run while it has active lines). Job variables come from the CI YAML and from `--variable`; do not use `--variable` to pass a key, token or password. For the same reason the script clears `GCL_*` variables (the tool reads them as options and job variables).
- A `# @InjectSSHAgent` job runs without the agent, so its PASS says nothing about SSH access. A `trigger:` job starts its child pipeline in the same sandbox when its config is a local file; a trigger that points at another project, a template or a URL does nothing here, and the job still passes. On macOS the tool gives an `# @InjectSSHAgent` job the host's SSH agent by itself, so the script refuses to run a pipeline that has one, or a `trigger:` job, whose child pipeline it cannot see.
- A job without `image:` runs in `bash:5.2` (`SANDBOX_IMAGE=<image>` picks another): bash and busybox tools on Alpine, `apk` included; no git and no language runtime.
- No network, unless a job that the run starts declares `services:`: those need a Docker network, so the whole run then gets the default bridge network with outbound access (`network: bridge` on the `gcl-sandbox:` line). Only `ssh`, `scp`, `sftp` and `rsync` are stubbed: in such a run a job that reaches a server any other way (`curl`, `wget`, an API client) does it for real. So name the jobs, and keep a job that deploys that way out of the run. `SANDBOX_NETWORK=none` or `bridge` overrides the choice; with `none` the tool refuses jobs that have `services:`.
- `tags:` are ignored: every job runs locally, whichever runner it asks for.
- Jobs that depend on commit history or on GitLab-only variables see less than on GitLab: GitLab's `secret_detection` scans the files, not the commit range. Treat such a PASS as weaker evidence.
- The tool removes its containers and volumes when a run ends, a failed or interrupted one included; logs and artifacts stay. The script creates one temporary directory (`mktemp -d`) and removes it on exit.

`SANDBOX_IMAGE` and `SANDBOX_NETWORK` are read by the script only.

## 4. SSH jobs: read what the server would receive

Output of `gcl-sandbox.sh 'deploy'` for a small fictional pipeline, shortened:

```text
deploy $ ssh -T -p 22 "$SSH_USER@$SSH_HOST" << DEPLOY # collapsed multi-line command
deploy > [stub] ssh -T -p 22 deploy@example.com
deploy > [stub]     set -e
deploy > [stub]     cd /srv/app
 PASS  deploy
```

The `[stub]` lines (the script is cut after 200 lines) are what the job sends over ssh, with CI variables expanded: where it connects, what it deletes, what it runs. The stub always exits 0: the job passes and the jobs after it run. The lines cannot show how the server answers, and in a run with a network they are not the job's whole remote effect. What a command does in this repository is read from the checkout, not from the sandbox: which paths `git clean -fd` keeps is decided by `.gitignore`, what a build tool runs by its own configuration.

- Another host, user or branch: `--variable <NAME>=<value>` for the variable the job uses.
- `command not found` for anything but the stubbed commands: the program exists on the runner but not in the image. Pick a fuller `SANDBOX_IMAGE`, or stop at the stub output.

## What to report

Keep it short: the question was about the pipeline, not about the tool. Write it in the user's language; the template shows the content. Say what was simulated (branch, source, variable overrides) and what was not exercised: a `PASS` in the sandbox means the script reached the stub, not that the deploy works.

```text
Pipeline is valid: YAML parses, includes resolve, schema passes.

A push of the current branch (<branch>) would start:
| Job | Stage | When |
|---|---|---|
| <job> | <stage> | automatic |
| <job> | <stage> | manual; blocks the pipeline until someone runs it (allow_failure: false) |
| <job> | <stage> | manual, allowed to fail |
| <job> | <stage> | only after a failure (`when: on_failure`) |

Sandbox: <jobs> PASS. "<job>" would connect to <user>@<host> and run <the commands>.

Not checked: how the server responds (the sandbox replaces ssh); which runner picks each
job up (tags are ignored locally); CI/CD variables that exist only in GitLab's settings.
Templates were read from gitlab.com HEAD.
```

## Troubleshooting

| Message | Cause and fix |
|---|---|
| `<dir>/.gitlab-ci.yml could not be found` | No such file in the directory the tool works from: the current directory, or the git root when started inside a repository. Change to the repository root. |
| `.gitlab-ci.yml not found in cwd, falling back to git root directory` | Informational: the tool was started in a subdirectory. It works from the git root and keeps its working files there. |
| `<job> could not be found` | No job of that name in the pipeline; usually a typo. Copy the name from `--list-all`. |
| `You cannot use --stage when starting individual jobs` | `--stage` and job names were given together. Use one of the two. |
| `<job> @Interactive decorator cannot be used with --no-shell-executor-no-image` | A job has the `# @Interactive` decorator, which only the shell executor supports. Such a pipeline cannot run in the sandbox; sections 1–2 still work. |
| `<job> @Interactive decorator cannot have image: and must be when:manual` | The `# @Interactive` job is not `when: manual` (or has an `image:`). The tool requires both; fix the config. |
| `<job> @InjectSSHAgent can only be used with image:` | A job has the `# @InjectSSHAgent` decorator without `image:`. The tool refuses that even for a listing. Add `--shell-executor-no-image=false` to the listing command: a listing starts nothing either way. |
| `YAMLException: <problem> (line:col)` | YAML syntax error at that position. |
| `job must have script specified` | The job has no `script:`; often a misspelt key such as `scrpt:`, which the schema check cannot report. |
| `'key' property is not expected to be here at <job> [#/additionalProperties]` | A misspelt job key; the message names it. |
| `<job> script contains non string value` | A script line was parsed as a mapping: an unquoted line that contains `: `. Quote the line or use a block scalar `\|`. |
| `Local include file cannot be found <file>` | Wrong path (`include: local` is relative to the repository root), or the file is not in git yet: the tool resolves local includes only among files git knows, so `git add` it. |
| `Remote include could not be fetched … 404` | The template name is wrong or no longer exists at gitlab.com HEAD. |
| `TypeError: Cannot convert undefined or null to object` right after start | `.gitlab-ci-local-variables.yml` is wrapped in `variables:`. It is a flat map, one `KEY: value` per line. |
| `TypeError [ERR_INVALID_ARG_TYPE] … paths[1] … Array` | `--variables-file` was given more than once on one command line; the tool neither merges nor overrides them. Give it once. |
| `Avoid overriding predefined variables […]` | Expected after `--variable CI_…`; hide it with `--ignore-predefined-vars <names>`. |
| `Unable to retrieve default remote branch, falling back to main` | `origin/HEAD` is not set locally. Harmless unless rules use `CI_DEFAULT_BRANCH`; `git remote set-head origin <branch>` fixes it. |
| A message that starts with `gcl-sandbox:` | The script refused with exit code 2, and its message says why: an option it does not forward, an option without a value, a directory without `.gitlab-ci.yml` (a config at a custom path cannot run in the sandbox), an active `.gitlab-ci-local-env`, a `# @InjectSSHAgent` or `trigger:` job on macOS, or an unknown `SANDBOX_NETWORK`. No job was started; the read-only commands of sections 1–2 still work. |
| `Cannot connect to the Docker daemon … Is the docker daemon running?` | Docker is not running. Start it, or keep to sections 1–2. |
| `Unknown argument: <name>` | A `GCL_…` variable is set in the shell, with a name the tool does not know (`GCL_SOME_OPTION` shows as `someOption`). The tool reads `GCL_…` as options, and `GCL_VARIABLE_<NAME>` as a job variable. |
| A job starts in `shell` instead of an image | The tool was started without the sandbox script, so the job ran on the host and what it did there was real. Say so, undo what can be undone, and start jobs through the sandbox script only. |
| `Cannot add service network alias with network mode 'none'` | A job that ran has `services:` under `SANDBOX_NETWORK=none`, or under `auto` when it was not recognised as started. The tool leaves that job's container and volumes; rerun with `SANDBOX_NETWORK=bridge` and remove them. |
| `… not found` for a file that exists locally | Only tracked files reach the job. |
| `… didn't provide valid matches` after `git remote get-url origin` | The remote URL has a form the tool cannot parse (a local path, for instance); `CI_PROJECT_*` and `CI_SERVER_*` are then guesses, and in a run jobs see `fallback.group/fallback.project`. Harmless for listing. |
| `artifacts from <job> was empty` | Informational: the earlier job left nothing for this one. |
| `docker volume ls` shows `gcl-…` volumes | Left by a run that did not end by itself: the tool was killed outright, or it refused a job (`Cannot add service network alias …`). A killed run leaves its job's container running until the script ends. `docker ps -a --filter volume=<name>` shows the container that mounts them. Remove only what your own run left; leave the rest. |

## After the first run

The tool creates `.gitlab-ci-local/` (cached includes, merged config, logs, artifacts, and `builds/`, a copy of the tracked files for the docker executor), even for `--list`. After a run it writes its own `.gitignore` into that directory; either way git lists the directory as untracked. Add `.gitlab-ci-local/` to the project `.gitignore` once and say so in the report.
