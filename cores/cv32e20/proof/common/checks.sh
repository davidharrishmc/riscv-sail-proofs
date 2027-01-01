# checks.sh: what each build is checked for besides its assertions.  Source it.
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# Origin: cv32e40p-v1/proof/common/checks.sh, unchanged except this line.
lists=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

# ports <output.json> <module> <slang options and files...>: the ports of a module, for ties.py
ports() {
  local file=$1 module=$2; shift 2      # one module: the others below it are inlined
  yosys -q -p "plugin -i slang; read_slang --top $module $*; json -o $file $module" > "${file%.json}.out" 2>&1
}

# constraints <design.il> <name in the lists> <ties.json> <top> [<instance>=<module.json>]...
constraints() {
  local il=$1 name=$2 ties=$3 top=$4; shift 4
  python3 "$lists/common/assumptions.py" "$il" "$name" "$lists/assumptions.txt" && python3 "$lists/common/ties.py" "$ties" "$top" "$name" "$lists/ties.txt" "$@"
}
