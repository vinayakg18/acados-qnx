#!/usr/bin/env bash
# Host-side (WSL/Linux) Python environment for generating acados solver C code.
# The generated C code is then cross-compiled for QNX.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VENV="${VENV:-$HOME/.venvs/acados-qnx}"

python3 -m venv "$VENV"
"$VENV/bin/pip" install --upgrade pip
"$VENV/bin/pip" install -e "$ROOT/third_party/acados/interfaces/acados_template"

echo "Done. Activate with:  source $VENV/bin/activate"
