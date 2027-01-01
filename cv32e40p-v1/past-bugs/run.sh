#!/usr/bin/env bash
# run.sh: does the proof notice the past bugs?  Runs ../proof/patch.sh, with its control, on each patch in patches/
# usage: run.sh <output directory> [jobs] [name...]        for example: run.sh /tmp/past 1 csr_missing
# Exits 0 only if every bug is caught and every control passes.
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
here=$(cd "$(dirname "$0")" && pwd)
PATCHES=$here/patches exec "$here/../planted-bugs/run.sh" "$@"
