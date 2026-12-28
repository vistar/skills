#!/usr/bin/env bash
# Start gitlab-ci-local jobs in throwaway containers instead of on this machine.
#
# gitlab-ci-local runs every job without `image:` through the shell executor: directly on the
# host, with its SSH agent, keys and ~/.ssh. A deploy job started that way is a real deploy.
# This wrapper closes that path: every job gets a docker executor, the SSH agent is replaced by
# /dev/null, variable files are not read, and jobs have no network, except in a run that
# starts a job with `services:`.
#
# Usage, from the project root:
#   gcl-sandbox.sh [job ...] [option ...]
#
# Only job names and the options in $opts are forwarded. The last option on a command line
# wins in gitlab-ci-local, so a forwarded --shell-executor-no-image, --volume or --network
# could put a job back on the host, mount host paths or open the network.
#
# SANDBOX_IMAGE    image for jobs without `image:`   (bash:5.2)
# SANDBOX_NETWORK  auto | none | bridge              (auto: none, or bridge if a job this run starts has `services:`)
# Both are read by this script only. A name starting with GCL_ would be read by gitlab-ci-local.
set -euo pipefail

opts=" variable unset-variable ignore-predefined-vars stage manual "

die() { echo "gcl-sandbox: $*" >&2; exit 2; }

# job names and --manual targets, one per line, for the exact-match lookups below; and the
# stage, which narrows a run without job names
stage=
jobs=()
manuals=()
skip=
name=
for arg in "$@"; do
  if [ -n "$skip" ]; then value=$arg; skip=
  else
    case $arg in -*) name=${arg%%=*} ;; *) jobs+=("$arg"); continue ;; esac
    case " $opts " in
      *" ${name#--} "*) ;;
      *) die "$name is not forwarded by the sandbox. Allowed: job names, --variable, --unset-variable, --ignore-predefined-vars, --stage, --manual" ;;
    esac
    if [ "$name" = "$arg" ]; then skip=1; continue; fi
    value=${arg#*=}
  fi
  case $name in
    --stage) stage=$value ;;
    --manual) manuals+=("$value") ;;
  esac
done
# An option left without its value would reach the tool as a switch: a bare --stage runs
# the whole pipeline instead of one stage.
[ -z "$skip" ] || die "$name is missing its value"
named=$([ ${#jobs[@]} -eq 0 ] || printf '%s\n' "${jobs[@]}")
manual=$([ ${#manuals[@]} -eq 0 ] || printf '%s\n' "${manuals[@]}")

[ -f .gitlab-ci.yml ] || die "run from the project root: .gitlab-ci.yml is not in $PWD"
# .gitlab-ci-local-env is a dotenv of options: a line sets what the command line does not
# set (volumes, devices, the docker command), and VARIABLE=<NAME>=<value> adds a job variable.
# The sandbox cannot override either. The same file under --home is not read: that is a fresh
# directory here.
if grep -qvE '^[[:space:]]*(#|$)' .gitlab-ci-local-env 2>/dev/null; then
  die ".gitlab-ci-local-env has active lines; the sandbox does not run with it, because the tool would apply its options around the sandbox flags"
fi
# The tool reads GCL_* variables as options, and GCL_VARIABLE_<NAME> as a job variable.
for name in $(env | sed -n 's/^\(GCL_[A-Za-z0-9_]*\)=.*/\1/p'); do unset "$name"; done

stub_dir=$(mktemp -d)
trap 'rm -rf -- "$stub_dir"' EXIT
image=${SANDBOX_IMAGE:-bash:5.2}
network=${SANDBOX_NETWORK:-auto}
isolate=(--home "$stub_dir" --variables-file /dev/null --shell-executor-no-image=false)

# The listing validates the config and makes the tool write the merged configuration to
# .gitlab-ci-local/expanded-gitlab-ci.yml, which the checks below read.
gitlab-ci-local "${isolate[@]}" "$@" --list-csv-all >"$stub_dir/jobs.csv"
# On macOS the tool mounts the host's SSH agent into a `# @InjectSSHAgent` job by itself,
# whatever SSH_AUTH_SOCK says. The sandbox cannot take that away from such a pipeline, nor
# from one that starts child pipelines (`trigger:`), whose configuration is not known here.
if [ "$(uname -s)" = Darwin ] && grep -qE '^  (gclInjectSSHAgent: true|trigger:)' .gitlab-ci-local/expanded-gitlab-ci.yml; then
  die "this pipeline has a job with # @InjectSSHAgent or a trigger: job, and on macOS the tool can give a job the host's SSH agent; the sandbox runs such a pipeline on Linux only"
fi

if [ "$network" = auto ]; then
  network=none
  # The tool refuses to start a job that has `services:` without a network, and leaves that
  # job's container and volumes behind. Which jobs a run starts follows the tool: the named
  # jobs; or, without names, every job of the selected stage that is neither `never` nor
  # `manual` (`when: on_failure` included: whether it runs is decided later), plus the
  # `--manual` ones of that stage. A coarser rule, network for every pipeline that has
  # `services:` anywhere, would hand the network to deploy jobs that do not need it.
  if awk -v named="$named" -v stage="$stage" -v manual="$manual" '
    function listed(names, key) { return index("\n" names "\n", "\n" key "\n") }
    FNR == 1 { file++ }
    file == 1 {
      if ($0 ~ /^[^ ].*:$/) { job = substr($0, 1, length($0) - 1); list = 0 }
      else if ($0 ~ /^  services:/) list = 1
      else if ($0 ~ /^  [^ ]/) list = 0
      else if (list && $0 ~ /^ *- /) services[job] = 1
      next
    }
    FNR > 1 {
      split($0, f, ";")
      # the instances of a parallel:matrix job are listed as "job: [variant]"
      base = f[1]; sub(/: \[.*\]$/, "", base)
      if (!(base in services)) next
      if (named != "") { if (!listed(named, f[1]) && !listed(named, base)) next }
      else {
        if (stage != "" && f[2] != stage) next
        if (f[3] == "never" || f[3] == "manual") {
          if (!listed(manual, f[1]) && !listed(manual, base)) next
        }
      }
      found = 1
    }
    END { exit !found }' .gitlab-ci-local/expanded-gitlab-ci.yml "$stub_dir/jobs.csv"; then
    network=bridge
    reason="a job this run starts has services:"
  fi
fi
case $network in
  none) isolate+=(--network none) ;;
  bridge) ;;
  *) die "SANDBOX_NETWORK must be auto, none or bridge" ;;
esac

# ssh-stub.sh takes the place of the ssh client tools on their usual paths, so that a job
# which resets PATH or calls /usr/bin/ssh gets the stub as well. Docker creates a path that
# the image does not have.
stubs=()
for cmd in ssh scp sftp rsync; do
  install -m 755 "$(dirname -- "${BASH_SOURCE[0]}")/ssh-stub.sh" "$stub_dir/$cmd"
  for dir in /usr/local/bin /usr/bin /bin; do stubs+=(--volume "$stub_dir/$cmd:$dir/$cmd:ro"); done
done

echo "gcl-sandbox: docker executor; image for jobs without image: $image; stubbed: ssh scp sftp rsync; network: $network${reason:+ ($reason)}; variable files: none" >&2
SSH_AUTH_SOCK=/dev/null gitlab-ci-local --default-image "$image" --artifacts-to-source=false \
  "${isolate[@]}" "$@" "${stubs[@]}"
