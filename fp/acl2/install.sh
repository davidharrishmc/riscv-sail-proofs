#!/usr/bin/env bash
# install.sh: install ACL2 with the books that the link to IEEE 754 needs, without root.  Only this link uses ACL2; it takes 2 GB and about an hour
# usage: install.sh <prefix> [jobs]      the same prefix as for install-tools.sh, which comes first
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -euo pipefail
[ $# -ge 1 ] || { echo "usage: install.sh <prefix> [jobs]" >&2; exit 1; }
case "$(uname -sm)" in # SBCL is the Lisp under ACL2
  "Linux x86_64") sbcl=x86-64-linux-glibc2.31 sum=9ca769c1a656d37a7a4311087e4f7ceed24ab5f34b3a0689ef5b33c127a39454 ;;
  "Linux aarch64") sbcl=arm64-linux-glibc2.31 sum=f20bb0e5939fe5f49a77bb1689f96d40117e955001dc8b4a2635af3990e881ca ;;
  "Darwin arm64") sbcl=arm64-darwin sum=34a093f0f86bc668af986fa05d01610cfca9976b2e3bc15d671a769b3ab141e3 ;;
  *) echo "install.sh: only Linux on x86-64 and aarch64, and macOS on Apple silicon, are supported" >&2; exit 1 ;;
esac
mkdir -p "$1/bin"
prefix=$(cd "$1" && pwd -P)
jobs=${2:-2}
tmp=$(mktemp -d "$prefix/tmp.XXXXXX")
trap 'rm -rf "${tmp:?}"' EXIT

if [ ! -d "$prefix/sbcl-2.5.11" ]; then
  curl -fsSL --retry 3 -o "$tmp/sbcl" "https://github.com/roswell/sbcl_bin/releases/download/2.5.11/sbcl-2.5.11-$sbcl-binary.tar.bz2"
  echo "$sum  $tmp/sbcl" | sha256sum --check --quiet
  mkdir "$tmp/unpacked"
  tar -xf "$tmp/sbcl" -C "$tmp/unpacked" --strip-components=1
  (cd "$tmp/unpacked" && INSTALL_ROOT="$prefix/sbcl-2.5.11" sh install.sh) > "$prefix/sbcl.log" 2>&1
fi
export SBCL_HOME=$prefix/sbcl-2.5.11/lib/sbcl PATH=$prefix/sbcl-2.5.11/bin:$PATH
acl2=$prefix/acl2-8.7
if [ ! -d "$acl2" ]; then
  echo "Fetching ACL2 8.7"
  git init -q "$tmp/acl2"
  # some large files of the repository are in Git LFS.  The books here do not need them, and git-lfs may be missing
  for key in process smudge clean; do git -C "$tmp/acl2" config "filter.lfs.$key" ""; done
  git -C "$tmp/acl2" config filter.lfs.required false
  git -C "$tmp/acl2" fetch -q --depth 1 https://github.com/acl2/acl2 bc6f4f49e81a0711214a8d91f0d06e0e084d2204
  git -C "$tmp/acl2" -c advice.detachedHead=false checkout -q FETCH_HEAD
  mv "$tmp/acl2" "$acl2"
fi
if [ ! -x "$acl2/saved_acl2" ]; then
  echo "Building ACL2, log in $prefix/acl2.log"
  make -C "$acl2" LISP=sbcl > "$prefix/acl2.log" 2>&1 || { tail -n 20 "$prefix/acl2.log" >&2; exit 1; }
fi
echo "Certifying its books, log in $prefix/acl2-books.log"
cd "$acl2/books"
build/cert.pl --acl2 "$acl2/saved_acl2" -j "$jobs" rtl/rel11/lib/top arithmetic-5/top centaur/sv/top centaur/fgl/top centaur/vl/loader/top std/util/defconsts oslib/ls \
  > "$prefix/acl2-books.log" 2>&1 || { tail -n 20 "$prefix/acl2-books.log" >&2; exit 1; }
echo "Installed ACL2 8.7 in $acl2"
