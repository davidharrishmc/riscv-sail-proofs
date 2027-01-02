#!/usr/bin/env bash
# fetch-rtl.sh: get the unmodified RTL and configurations of CORE-V Wally from GitHub, into the directories src and config next to this script
# usage: fetch-rtl.sh [commit or branch of cvw]
# Without an argument it takes the pinned commit, which is in the file cvw-commit and is the one that the proofs are for.
# That commit is the one of the main branch in the file cvw-base, and the first four commits of a pull request that is not merged.  The script gets both, so that identify.sh can compare them.
# The git directory of the copy is cvw.git, so that this script and bin/formal-wally can tell which commit it is and whether it was changed.
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -euo pipefail
[ $# -le 1 ] || { echo "usage: fetch-rtl.sh [commit or branch of cvw]" >&2; exit 1; }
cd "$(dirname "$0")"
url=https://github.com/openhwfoundation/cvw
pinned=$(cat cvw-commit)
want=${1:-$pinned}
rtl() { git --git-dir=cvw.git --work-tree=. "$@"; }
changes() { rtl status --porcelain --ignored -- src config; }
die() { echo "fetch-rtl.sh: $*" >&2; exit 1; }

if [ -e cvw.git ]; then
  changed=$(changes)
  [ -z "$changed" ] || die "src or config differ from commit $(rtl rev-parse HEAD). Remove cvw.git, src and config to get them again"
elif [ -e src ] || [ -e config ]; then
  die "src or config is here already, and did not come from this script"
fi
if [ "$(rtl rev-parse HEAD 2> /dev/null)" != "$want" ]; then
  tmp=$(mktemp -d ./tmp.XXXXXX)
  trap 'rm -rf "$tmp"' EXIT
  git init -q --bare "$tmp/cvw.git"
  git -C "$tmp/cvw.git" fetch -q --depth 1 "$url" "$want"
  git -C "$tmp/cvw.git" update-ref --no-deref HEAD FETCH_HEAD
  git -C "$tmp/cvw.git" config core.bare false
  rm -rf cvw.git src config
  mv "$tmp/cvw.git" cvw.git
  rtl checkout -q HEAD -- src config
fi
commit=$(rtl rev-parse HEAD)
changed=$(changes)
[ -z "$changed" ] || die "src or config differ from commit $commit"
if [ "$commit" = "$pinned" ]; then
  base=$(cat cvw-base)
  rtl cat-file -e "$base^{commit}" 2> /dev/null || rtl fetch -q --depth 1 "$url" "$base:refs/cvw-base"
fi
echo "The RTL is in $PWD/src and $PWD/config, unchanged from cvw commit $commit"
[ "$commit" = "$pinned" ] || echo "This is NOT the pinned commit $pinned. What the README files say is about the pinned one"
