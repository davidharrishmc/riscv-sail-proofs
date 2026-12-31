#!/usr/bin/env bash
# fetch-rtl.sh: get the unmodified RTL of CV32E40P v1.0.0 from GitHub, into the directory cv32e40p next to this script
# usage: fetch-rtl.sh
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -euo pipefail
url=https://github.com/openhwfoundation/cv32e40p
commit=120ac3ee79ef56a57fe07dd8701cd4ee94458fd5      # the tag cv32e40p_v1.0.0
here=$(cd "$(dirname "$0")" && pwd)
rtl=$here/cv32e40p
if [ ! -e "$rtl" ]; then
  tmp=$(mktemp -d "$here/tmp.XXXXXX")
  trap 'rm -rf "$tmp"' EXIT
  git init -q "$tmp/cv32e40p"
  git -C "$tmp/cv32e40p" fetch -q --depth 1 "$url" "$commit"
  git -C "$tmp/cv32e40p" -c advice.detachedHead=false checkout -q "$commit"
  mv "$tmp/cv32e40p" "$rtl"
fi
if [ "$(git -C "$rtl" rev-parse HEAD)" != "$commit" ] || [ -n "$(git -C "$rtl" status --porcelain)" ]; then
  echo "fetch-rtl.sh: $rtl is not the unchanged commit $commit" >&2
  exit 1
fi
echo "The RTL is in $rtl, commit $commit"
