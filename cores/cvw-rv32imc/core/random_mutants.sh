#!/usr/bin/env bash
# random_mutants.sh: plant 60 bugs in the core at places that Yosys chooses.  ../../cvw-common/random_mutants.sh does the work and explains the results and settings
# usage: random_mutants.sh <output directory> [number of a place...]
# The seed was chosen before the first run.  random_mutants.md has the results.
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
here=$(cd "$(dirname "$0")" && pwd)
seed=20270101
exec "$here/../../cvw-common/random_mutants.sh" "$here" core.sby 60 $seed 11 "$@"
