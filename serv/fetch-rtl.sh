#!/usr/bin/env bash
# fetch-rtl.sh: get the unmodified RTL of SERV and of its multiplier and divider from GitHub, into the directory rtl next to this script
# usage: fetch-rtl.sh
# Adapted from cv32e40p-v1/fetch-rtl.sh
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
get() { # name, url, commit
  local rtl=$here/rtl/$1 url=$2 commit=$3 tmp
  if [ ! -e "$rtl" ]; then
    mkdir -p "$here/rtl"
    tmp=$(mktemp -d "$here/rtl/tmp.XXXXXX")
    git init -q "$tmp/$1"
    git -C "$tmp/$1" fetch -q --depth 1 "$url" "$commit"
    git -C "$tmp/$1" -c advice.detachedHead=false checkout -q "$commit"
    mv "$tmp/$1" "$rtl"
    rmdir "$tmp"
  fi
  if [ "$(git -C "$rtl" rev-parse HEAD)" != "$commit" ] || [ -n "$(git -C "$rtl" status --porcelain)" ]; then
    echo "fetch-rtl.sh: $rtl is not the unchanged commit $commit" >&2
    exit 1
  fi
  echo "The RTL is in $rtl, commit $commit"
}
get serv https://github.com/olofk/serv f200eb2ed7b69ac1c6b8eddd47654522aeee5ce8
get mdu https://github.com/zeeshanrafique23/mdu.git 8016099f24422e62fdd32c6f684a54cf4e4d868b
