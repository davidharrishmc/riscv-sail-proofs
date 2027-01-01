#!/usr/bin/env bash
# fetch-rtl.sh: get the unmodified RTL and configurations of CORE-V Wally from GitHub, into the directories src and config next to this script
# usage: fetch-rtl.sh
# The commit is in the file cvw-commit. At the end the script compares src, config and the files of the proof with SHA256SUMS, the checksums of the files of the run.
# Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -euo pipefail
cd "$(dirname "$0")"
commit=$(cat cvw-commit)
if [ ! -e src ] && [ ! -e config ]; then
  tmp=$(mktemp -d ./tmp.XXXXXX)
  trap 'rm -rf "$tmp"' EXIT
  git init -q "$tmp/cvw"
  git -C "$tmp/cvw" fetch -q --depth 1 https://github.com/openhwfoundation/cvw "$commit"
  git -C "$tmp/cvw" archive "$commit" src config | tar -x -C "$tmp"
  mv "$tmp/src" "$tmp/config" .
fi
sha256sum --check --quiet SHA256SUMS || { echo "fetch-rtl.sh: these files are not those of the run" >&2; exit 1; }
echo "The RTL is in $PWD/src and $PWD/config, from cvw commit $commit. It and the files of the proof are those of the run"
