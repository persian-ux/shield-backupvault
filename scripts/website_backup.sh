#!/bin/bash

set -Eeuo pipefail
umask 077

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

SOURCE="/var/www/shield-demo/"
BACKUP_ROOT="$PROJECT_DIR/backups/website"
ARCHIVE_ROOT="$PROJECT_DIR/backups/website_archives"
LOG_DIR="$PROJECT_DIR/logs"
ENCRYPT_SCRIPT="$PROJECT_DIR/scripts/encrypt_backup.py"

TIMESTAMP=$(date +"%Y-%m-%d_%H-%M-%S")

DESTINATION="$BACKUP_ROOT/$TIMESTAMP"
ARCHIVE_FILE="$ARCHIVE_ROOT/website_${TIMESTAMP}.tar.gz"
ENCRYPTED_FILE="$PROJECT_DIR/staging/encrypted/website_${TIMESTAMP}.tar.gz.enc"
LOG_FILE="$LOG_DIR/website_backup.log"

mkdir -p "$BACKUP_ROOT" "$ARCHIVE_ROOT" "$LOG_DIR"

exec > >(tee -a "$LOG_FILE") 2>&1

echo "======================================"
echo " SHIELD BACKUPVAULT - WEBSITE BACKUP"
echo " Started: $(date)"
echo "======================================"

for cmd in rsync tar python3 mc; do
    command -v "$cmd" >/dev/null || {
        echo "ERROR: Required command not found: $cmd"
        exit 1
    }
done

if [[ ! -d "$SOURCE" ]]; then
    echo "ERROR: Website source not found: $SOURCE"
    exit 1
fi

echo "[1/5] Creating website snapshot..."

mkdir "$DESTINATION"
rsync -a -- "$SOURCE" "$DESTINATION/"

if [[ -z "$(find "$DESTINATION" -mindepth 1 -print -quit)" ]]; then
    echo "ERROR: Website snapshot is empty."
    exit 1
fi

echo "[2/5] Creating TAR.GZ archive..."

tar -czf "$ARCHIVE_FILE" -C "$BACKUP_ROOT" "$TIMESTAMP"
chmod 600 "$ARCHIVE_FILE"

if [[ ! -s "$ARCHIVE_FILE" ]]; then
    echo "ERROR: Website archive is missing or empty."
    exit 1
fi

echo "[3/5] Encrypting website archive..."

python3 "$ENCRYPT_SCRIPT" "$ARCHIVE_FILE"

if [[ ! -s "$ENCRYPTED_FILE" ]]; then
    echo "ERROR: Encrypted website archive not found."
    exit 1
fi

echo "[4/5] Uploading encrypted archive to MinIO..."

mc cp "$ENCRYPTED_FILE" local/shield-backups/

echo "[5/5] Verifying remote website backup..."

mc stat "local/shield-backups/$(basename "$ENCRYPTED_FILE")"

echo "======================================"
echo " WEBSITE BACKUP COMPLETED SUCCESSFULLY"
echo " Snapshot: $DESTINATION"
echo " Archive: $ARCHIVE_FILE"
echo " Encrypted: $ENCRYPTED_FILE"
echo " Finished: $(date)"
echo "======================================"
