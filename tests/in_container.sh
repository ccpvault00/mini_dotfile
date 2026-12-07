#!/usr/bin/env bash
# Runs as root inside a throwaway container (see tests/docker.sh): install the tools a typical
# server has (stow on Debian/Ubuntu; rocky has none in its base repos, which exercises the fallback),
# then run the suite as a fresh non-root user, like a new account on a shared server.
set -euo pipefail

if command -v apt-get >/dev/null 2>&1; then
  apt-get update -qq >/dev/null
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq tmux git zsh procps stow bsdmainutils less python3 >/dev/null 2>&1
elif command -v dnf >/dev/null 2>&1; then
  dnf install -y -q tmux git zsh procps-ng diffutils util-linux less python3 >/dev/null
else
  echo "in_container.sh: no apt-get or dnf" >&2
  exit 1
fi

useradd -m tester
cp -r /repo /tmp/mini_dotfile
chown -R tester /tmp/mini_dotfile
# Log to a file, then print it: on ubuntu:18.04 output written straight to docker's tty-less
# stdout was cut off after the tmux tests.
rc=0
su tester -c 'SKIP_NVIM=1 bash /tmp/mini_dotfile/tests/run.sh >/tmp/run.log 2>&1' || rc=$?
cat /tmp/run.log
exit "$rc"
