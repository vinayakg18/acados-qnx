#!/usr/bin/env bash
# Apply this repo's QNX patches to the BLASFEO / HPIPM / acados submodules.
# Safe to run repeatedly: already-applied patches are skipped.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
apply() {  # apply <submodule dir> <patch>
  local dir="$1" patch="$2"
  if git -C "$dir" apply --reverse --check "$patch" 2>/dev/null; then
    echo "already applied: $(basename "$patch")"
  else
    git -C "$dir" apply "$patch" && echo "applied: $(basename "$patch")"
  fi
}
apply "$ROOT/third_party/acados/external/blasfeo" "$ROOT/patches/blasfeo-qnx.patch"
apply "$ROOT/third_party/acados/external/hpipm"   "$ROOT/patches/hpipm-qnx.patch"
