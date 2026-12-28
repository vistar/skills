#!/bin/sh
# Stand-in for ssh/scp/sftp/rsync inside the sandbox (see gcl-sandbox.sh).
# Prints the command line it was called with and, for ssh, the script piped to it. That is
# exactly what the real server would have received, with CI variables already expanded.
# Nothing is contacted.
name=${0##*/}

printf '[stub] %s' "$name"
for arg in "$@"; do
  case $arg in
    *[!A-Za-z0-9_@%+=:,./-]*) printf " '%s'" "$(printf '%s' "$arg" | sed "s/'/'\\\\''/g")" ;;
    *) printf ' %s' "$arg" ;;
  esac
done
printf '\n'

if [ "$name" = ssh ] && [ ! -t 0 ]; then
  sed -e 's/^/[stub]   /' -e '200q'
fi

exit 0
