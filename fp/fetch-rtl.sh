#!/usr/bin/env bash
# fetch-rtl.sh: get the unmodified RTL of an FPU, into the directory rtl of its proof, and check that it is the stated version
# usage: fetch-rtl.sh cvfpu | hardfloat
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
[ $# = 1 ] || { echo "usage: fetch-rtl.sh cvfpu | hardfloat" >&2; exit 1; }
rtl=$here/$1/rtl
mkdir -p "$rtl"
tmp=$(mktemp -d "$rtl/tmp.XXXXXX")
trap 'rm -rf "$tmp"' EXIT

checkout() { # directory, url, commit
  [ -e "$rtl/$1" ] && return
  git init -q "$tmp/$1"
  git -C "$tmp/$1" fetch -q --depth 1 "$2" "$3"
  git -C "$tmp/$1" -c advice.detachedHead=false checkout -q "$3"
  mv "$tmp/$1" "$rtl/$1"
}

case $1 in
  cvfpu)
    checkout cvfpu https://github.com/openhwgroup/cvfpu 355c388ed0899643d41194aed22d3bd2c09e84b3
    # the version that this commit of CVFPU names as its submodule
    checkout common_cells https://github.com/pulp-platform/common_cells 6aeee85d0a34fedc06c14f04fd6363c9f7b4eeea ;;
  hardfloat) # a release archive, as there is no public repository of the Verilog version
    if [ ! -e "$rtl/HardFloat-1.zip" ]; then
      curl -fsSL --retry 3 -o "$tmp/HardFloat-1.zip" https://www.jhauser.us/arithmetic/HardFloat-1.zip
      mv "$tmp/HardFloat-1.zip" "$rtl/"
    fi ;;
  *) echo "fetch-rtl.sh: there is no FPU $1" >&2; exit 1 ;;
esac
"$here/identify.sh" "$1"
