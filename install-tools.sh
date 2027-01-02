#!/usr/bin/env bash
# install-tools.sh: install the pinned tools for the proofs of cores (RTL) without root, and print the PATH line to use
# usage: install-tools.sh <prefix>
# Runs on x86-64 and ARM (aarch64) Linux, and on Macs with Apple silicon.  Needs curl, git, make and a C++ compiler.
# On a Mac it also needs some packages of Homebrew, which it names, and builds Sail from source, because there is no download.
# First written for the proofs of CORE-V Wally in the directories cores/cvw-rv32e and cores/cvw-rv32imc.  Verilator, ARM and macOS were added later.
# Contains code adapted from CORE-V Wally, Copyright (C) 2026 Harvey Mudd College & Oklahoma State University
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -euo pipefail
[ $# = 1 ] || { echo "usage: install-tools.sh <prefix>" >&2; exit 1; }
case "$(uname -sm)" in # the names of the downloads, and their SHA-256 sums
  "Linux x86_64")
    oss=linux-x64 sail=x86_64 sim=Linux-x86_64
    oss_sum=ce7ae7e795440f7709025b589bd907950a409b4155b0be5828afb82d41e32d22
    sail_sum=8d7cd75624ece407d7001ad32905a13ae111d5cc1a055404f21510e113207e3f
    sim_sum=840cc6e51834ad9ef2906bb96f948aee6d5e18ddbe6d40fc30310c58b9d8893d ;;
  "Linux aarch64")
    oss=linux-arm64 sail=aarch64 sim=Linux-aarch64
    oss_sum=8b0a12ed5477a1858a82fcb2e4f6d4310e0998fbfea918dff3e8e05cc17a7d71
    sail_sum=bdb1d68ca6b3a9eb74c409e42e54f71e77418debe3376dabdaabf3b6cd2bcf2d
    sim_sum=6a322a627bbcb2fb378544521eede90f8a652bc018c41528774196618c9d39d8 ;;
  "Darwin arm64")
    oss=darwin-arm64 sail='' sim=Mac-arm64
    oss_sum=754e23cfc99a6a7f8e89e05516c0a2987eecf5dbbb0a7dae5b65fcaeb81aacf0
    z3_sum=e7cd325cb2210d3b241d0d5517a293677030f58c1771e196c4574ef99dc45168
    sim_sum=d4cb62003cac4e4b6771ea60477dc8d68ba0844e0afacb12ba1466bb9d801f3b ;;
  *) echo "install-tools.sh: only Linux on x86-64 and aarch64, and macOS on Apple silicon, are supported" >&2; exit 1 ;;
esac
mkdir -p "$1/bin"
prefix=$(cd "$1" && pwd -P)
tmp=$(mktemp -d "$prefix/tmp.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'echo "install-tools.sh: FAILED at line $LINENO" >&2' ERR

if [ -z "$sail" ]; then # the scripts need the GNU versions of the basic tools and a newer bash than that of macOS
  packages="bash coreutils findutils flock gmp gnu-sed grep opam pkgconf"
  # shellcheck disable=SC2086
  brew list --versions $packages > /dev/null || { echo "install-tools.sh: first run: brew install $packages" >&2; exit 1; }
  brew=$(brew --prefix)
  for package in coreutils findutils gnu-sed grep; do ln -sfn "$brew/opt/$package/libexec/gnubin"/* "$prefix/bin/"; done
  ln -sfn "$brew/opt/bash/bin/bash" "$brew/opt/flock/bin/flock" "$prefix/bin/"
  export PATH="$prefix/bin:$PATH"
fi

archive() { # directory, url, sha256
  [ -d "$prefix/$1" ] && return
  echo "Downloading $1"
  curl -fsSL --retry 3 -o "$tmp/archive" "$2"
  echo "$3  $tmp/archive" | sha256sum --check --quiet
  mkdir "$tmp/$1"
  tar -xf "$tmp/archive" -C "$tmp/$1" --strip-components=1
  mv "$tmp/$1" "$prefix/$1"
}

checkout() { # directory, url, commit, optional tag, optional build command
  [ -d "$prefix/$1" ] && return
  echo "Cloning $1"
  git init -q "$tmp/$1"
  git -C "$tmp/$1" fetch -q --depth 1 "$2" "$3" ${4:+"refs/tags/$4:refs/tags/$4"}
  git -C "$tmp/$1" -c advice.detachedHead=false checkout -q "$3"
  (cd "$tmp/$1" && eval "${5:-true}") > "$tmp/build.log" 2>&1 || { cat "$tmp/build.log" >&2; false; }
  mv "$tmp/$1" "$prefix/$1"
}

archive oss-cad-suite-20261116 \
  https://github.com/YosysHQ/oss-cad-suite-build/releases/download/2026-11-16/oss-cad-suite-$oss-20261116.tgz $oss_sum
if [ -n "$sail" ]; then
  archive sail-0.20.3 \
    https://github.com/rems-project/sail/releases/download/0.20.3-binary/sail-Linux-$sail.tar.gz $sail_sum
  ln -sfn ../sail-0.20.3/bin/sail ../sail-0.20.3/bin/z3 "$prefix/bin/"
else
  archive z3-4.13.0 https://github.com/Z3Prover/z3/releases/download/z3-4.13.0/z3-4.13.0-arm64-osx-11.0.zip $z3_sum
  ln -sfn ../z3-4.13.0/bin/z3 "$prefix/bin/"
  if [ ! -x "$prefix/opam/sail/bin/sail" ]; then
    echo "Building sail-0.20.3 and its compiler, log in $prefix/opam.log"
    export OPAMROOT="$prefix/opam" OPAMYES=1
    { opam init --bare --no-setup && opam switch create sail ocaml-base-compiler.5.4.1 &&
      opam install --switch sail --assume-depexts sail.0.20.3; } > "$prefix/opam.log" 2>&1 || { tail -n 50 "$prefix/opam.log" >&2; false; }
  fi
  printf '#!/bin/sh\nSAIL_DIR="%s" exec "%s" "$@"\n' "$prefix/opam/sail/share/sail" "$prefix/opam/sail/bin/sail" > "$prefix/bin/sail"
  chmod +x "$prefix/bin/sail"
fi
archive sail-riscv-sim-0.17.1 \
  https://github.com/riscv/sail-riscv/releases/download/0.17.1/sail-riscv-$sim.tar.gz $sim_sum
checkout cadical-2.1.3 https://github.com/arminbiere/cadical \
  f13d74439a5b5c963ac5b02d05ce93a8098018b8 rel-2.1.3 './configure && make -j "$(nproc)"'
checkout cake_lpr-2f20b14 https://github.com/tanyongkiam/cake_lpr \
  2f20b1486c7c22d9e78417c6e956004b3f0bf1f2 "" 'make cake_lpr'
checkout sail-riscv-0.17.1 https://github.com/riscv/sail-riscv \
  23337e32c831e3cb569f5c3ffd7e3bfea1c62524 0.17.1

# The OSS CAD Suite scripts find their files from their own path, so they need wrappers instead of links
for tool in sby slang yosys yosys-smtbmc bitwuzla yices-smt2 cvc5 verilator; do
  printf '#!/bin/sh\nexec "%s" "$@"\n' "$prefix/oss-cad-suite-20261116/bin/$tool" > "$prefix/bin/$tool"
  chmod +x "$prefix/bin/$tool"
done
ln -sfn ../cadical-2.1.3/build/cadical ../cake_lpr-2f20b14/cake_lpr \
  ../sail-riscv-sim-0.17.1/bin/sail_riscv_sim "$prefix/bin/"
ln -sfn sail-riscv-0.17.1 "$prefix/sail-riscv"
for tool in sby slang yosys yosys-smtbmc bitwuzla yices-smt2 cvc5 verilator sail z3 cadical cake_lpr sail_riscv_sim; do
  [ -x "$prefix/bin/$tool" ] || { echo "install-tools.sh: $tool is missing from $prefix/bin" >&2; exit 1; }
done

echo "Installed.  To put the tools on PATH:"
echo "export PATH=$prefix/bin:\$PATH"
