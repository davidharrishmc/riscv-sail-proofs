#!/usr/bin/env bash
# fetch-rtl.sh: get the unmodified RTL of CV32E20 (cve2) from GitHub, into the directory cve2 next to this script
# usage: fetch-rtl.sh
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -euo pipefail
url=https://github.com/openhwfoundation/cve2
commit=48e6c278868278fe24e8f7d7bfd7a1dff4d10e8e      # branch main, 2026-12-07 UTC; the repository has no tag
here=$(cd "$(dirname "$0")" && pwd)
rtl=$here/cve2
if [ ! -e "$rtl" ]; then
  tmp=$(mktemp -d "$here/tmp.XXXXXX")
  trap 'rm -rf "$tmp"' EXIT
  git init -q "$tmp/cve2"
  git -C "$tmp/cve2" fetch -q --depth 1 "$url" "$commit"
  git -C "$tmp/cve2" -c advice.detachedHead=false checkout -q "$commit"
  mv "$tmp/cve2" "$rtl"
fi
if [ "$(git -C "$rtl" rev-parse HEAD)" != "$commit" ] || [ -n "$(git -C "$rtl" status --porcelain)" ]; then
  echo "fetch-rtl.sh: $rtl is not the unchanged commit $commit" >&2
  exit 1
fi
echo "The RTL is in $rtl, commit $commit"
