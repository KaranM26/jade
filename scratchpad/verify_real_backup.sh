#!/usr/bin/env bash
# Gate row 8 — open a REAL .finlybackup with the Swift storage layer.
#
#   bash scratchpad/verify_real_backup.sh ~/Downloads/jade-backup-2026-08-12.finlybackup
#
# Without a secret it runs the structural + fail-closed checks only.
# To run the full decrypt, export the device secret FIRST, in your own shell:
#
#   read -rs JADE_BACKUP_SECRET && export JADE_BACKUP_SECRET
#   bash scratchpad/verify_real_backup.sh <file>
#   unset JADE_BACKUP_SECRET
#
# `read -rs` keeps it off screen and out of shell history. The secret is never written
# to disk, never committed, and never leaves this machine — it is the key to your
# financial data and belongs in the Keychain, not in a file or a chat window.
set -euo pipefail
cd "$(dirname "$0")/.."

FILE="${1:-}"
if [[ -z "$FILE" ]]; then echo "usage: $0 <path-to.finlybackup>"; exit 2; fi
if [[ ! -f "$FILE" ]]; then echo "no such file: $FILE"; exit 2; fi

export JADE_BACKUP_FILE="$FILE"
if [[ -n "${JADE_BACKUP_SECRET:-}" ]]; then
  echo "==> secret provided: running the full decrypt"
else
  echo "==> no secret: structural + fail-closed checks only"
  echo "    (see the header of this script to run the full decrypt)"
fi

cd native/ios/JadeStore && swift test --filter 'realBackup'
