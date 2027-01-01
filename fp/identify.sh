#!/usr/bin/env bash
# identify.sh: print what the proof of an FPU compares, and fail if the RTL is not the stated version, unchanged
# usage: identify.sh cvfpu | hardfloat
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
[ $# = 1 ] || { echo "usage: identify.sh cvfpu | hardfloat" >&2; exit 1; }
rtl=$here/$1/rtl
identify=$here/../identify.sh

archive() { # name, file, url, date, sha256: an archive has no branch or commit; its sha256 sum takes their place.  It is unpacked anew each time
  if ! echo "$5  $2" | sha256sum --check --quiet > /dev/null 2>&1; then echo "FAIL $1: $2 is not the archive with sha256 $5"; exit 1; fi
  python3 -I -c 'import shutil, sys, zipfile; shutil.rmtree(sys.argv[2], ignore_errors=True); zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' "$2" "$(dirname "$2")/unpacked"
  echo "SOURCE $1: $3, release archive without branch or commit, newest file $4, sha256 $5, unchanged"
}

case $1 in
  cvfpu)
    "$identify" source "RTL (CVFPU)" "$rtl/cvfpu" https://github.com/openhwgroup/cvfpu master - 355c388ed0899643d41194aed22d3bd2c09e84b3
    "$identify" source "RTL (common_cells, used by CVFPU)" "$rtl/common_cells" https://github.com/pulp-platform/common_cells master v1.21.0 6aeee85d0a34fedc06c14f04fd6363c9f7b4eeea ;;
  hardfloat)
    archive "RTL (HardFloat Release 1)" "$rtl/HardFloat-1.zip" https://www.jhauser.us/arithmetic/HardFloat-1.zip 2019-07-29 \
      6b3757c9fbfa2230c6a2b84605e39372cb589dd7500e979c4f0b8ecc8a03b14b ;;
  *) echo "identify.sh: there is no FPU $1" >&2; exit 1 ;;
esac
echo "SOURCE specification: fp/spec/fma_spec.sv of this repository, sha256 $(sha256sum "$here/spec/fma_spec.sv" | cut -d ' ' -f 1)"
"$identify" proof
