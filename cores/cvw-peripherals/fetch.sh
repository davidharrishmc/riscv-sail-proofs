#!/usr/bin/env bash
# fetch.sh: get the designs that are compared, by commit.  Each goes to its own directory.  Nothing of them is kept in this repository
# usage: fetch.sh <directory>
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -euo pipefail
dir=${1:?usage: fetch.sh <directory>}
mkdir -p "$dir"; dir=$(cd "$dir" && pwd)
identify=$(cd "$(dirname "$0")/../.." && pwd)/identify.sh
get() { # name, repository, branch, tag or -, commit, directories to check out (all without them)
  local d="$dir/$1" name=$1 url=$2 branch=$3 tag=$4 commit=$5; shift 5
  if [ "$(git -C "$d" rev-parse -q --verify HEAD 2> /dev/null)" != "$commit" ]; then
    rm -rf "${d:?}"; mkdir "$d"
    git -C "$d" init -q
    [ $# = 0 ] || git -C "$d" sparse-checkout set "$@"
    git -C "$d" fetch -q --depth 1 --filter=blob:none "$url" "$commit"
    git -C "$d" remote add origin "$url"; git -C "$d" config remote.origin.promisor true; git -C "$d" config remote.origin.partialclonefilter blob:none
    git -C "$d" -c advice.detachedHead=false checkout -q "$commit"
  fi
  "$identify" source "$name" "$d" "$url" "$branch" "$tag" "$commit"
}
# Wally: the head of pull request 2237.  The head of pull request 2272 and the commit that both start from are for one extra result
get cvw                https://github.com/openhwfoundation/cvw.git             "of pull request 2237" - a1300ffbe57fa371a5d5d10d5b79b821bc2f4304 src config
get cvw-2272           https://github.com/openhwfoundation/cvw.git             "of pull request 2272" - 07be527561f20af11f9be3da77db765f9ae69aed src config
get cvw-base           https://github.com/openhwfoundation/cvw.git             main   -      4a741a101ad5f04d494d7c2a8c1e17d099ad463e src config
# SiFive's SPI, GPIO and PWM, the PLIC of Rocket Chip, and what the generator needs
get rocket-chip-blocks https://github.com/chipsalliance/rocket-chip-blocks.git main   -      f8c7fddbd7639b15fefc968af59fcc4a8f7df73b
get rocket-chip        https://github.com/chipsalliance/rocket-chip.git        master -      55bcad0f59436de98ea510334121de8546b9e9d7
get diplomacy          https://github.com/chipsalliance/diplomacy.git          master -      fe5e131d4fc8adec14a3ce4a4935bb5c0a269871
get cde                https://github.com/chipsalliance/cde.git                master -      2bcaeae2b9914bd25497ce3c6fa62dc5ca80e09f
get hardfloat          https://github.com/ucb-bar/berkeley-hardfloat.git       master -      0ecaef097ce2accbd16a61613699450ed5533f29
# the UARTs
get uart16550          https://github.com/olofk/uart16550.git                  master -      dbc4d72fd5d12423cce84a3520900b3d79bfcd9b
get obi_peripherals    https://github.com/pulp-platform/obi_peripherals.git    main   -      d8454a28d984e1422d3a6738543703cba915dd91
get common_cells       https://github.com/pulp-platform/common_cells.git       master v1.37.0 c27bce39ebb2e6bae52f60960814a2afca7bd4cb
get obi                https://github.com/pulp-platform/obi.git                main   v0.1.3 c2141a653c755461ff44f61d12aeb5d99fc8e760
