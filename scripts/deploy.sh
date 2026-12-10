#!/usr/bin/env bash
# Copy a build folder (binary + lib/) to the QNX target over SSH.
#   ./scripts/deploy.sh build/race_car-qnx-GENERIC [user@host] [remote_dir]
set -euo pipefail
SRC="${1:?build folder}"
HOST="${2:-${QNX_TARGET_HOST:-root@192.168.122.200}}"
DEST="${3:-/data/home/root/$(basename "$SRC")}"
SSH_OPTS=(-o LogLevel=ERROR -o StrictHostKeyChecking=accept-new)
ssh "${SSH_OPTS[@]}" "$HOST" "mkdir -p $DEST"
# QNX's sshd supports scp; -r copies lib/ too. Symlinks are copied as files.
scp "${SSH_OPTS[@]}" -q -r "$SRC"/* "$HOST:$DEST/"
echo "Deployed to $HOST:$DEST"
