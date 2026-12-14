#!/bin/bash

set -Eeuo pipefail
umask 077

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

DATABASE_DIR="$PROJECT_DIR/staging/database"
ENCRYPTED_DIR="$PROJECT_DIR/staging/encrypted"
RESTORED_DIR="$PROJECT_DIR/staging/restored"
WEBSITE_DIR="$PROJECT_DIR/backups/website"
ARCHIVE_DIR="$PROJECT_DIR/backups/website_archives"
LOG_DIR="$PROJECT_DIR/logs"

BACKUP_RETENTION_DAYS=7
LOG_RETENTION_DAYS=30

echo "======================================"
echo " SHIELD BACKUPVAULT - CLEANUP"
echo " Started: $(date)"
echo "======================================"

# Verify required directories.
for dir in \
    "$DATABASE_DIR" \
    "$ENCRYPTED_DIR" \
    "$RESTORED_DIR" \
    "$WEBSITE_DIR" \
    "$ARCHIVE_DIR" \
    "$LOG_DIR"
do
    if [[ ! -d "$dir" ]]; then
        echo "ERROR: Directory not found: $dir"
        exit 1
    fi
done

echo "[1/5] Cleaning old SQL backups..."

find "$DATABASE_DIR" -type f -name "*.sql" \
    -mtime +"$BACKUP_RETENTION_DAYS" -print -delete

echo "[2/5] Cleaning old encrypted backups..."

find "$ENCRYPTED_DIR" -type f \
    \( -name "*.sql.enc" -o -name "*.tar.gz.enc" \) \
    -mtime +"$BACKUP_RETENTION_DAYS" -print -delete

echo "[3/5] Cleaning old website snapshots and archives..."

find "$WEBSITE_DIR" -mindepth 1 -maxdepth 1 -type d \
    -mtime +"$BACKUP_RETENTION_DAYS" -print -exec rm -rf -- {} +

find "$ARCHIVE_DIR" -type f -name "*.tar.gz" \
    -mtime +"$BACKUP_RETENTION_DAYS" -print -delete

echo "[4/5] Cleaning old decrypted recovery files..."

find "$RESTORED_DIR" -type f \
    \( -name "*.sql" -o -name "*.tar.gz" \) \
    -mtime +"$BACKUP_RETENTION_DAYS" -print -delete

echo "[5/5] Cleaning old logs..."

find "$LOG_DIR" -type f -name "*.log" \
    -mtime +"$LOG_RETENTION_DAYS" -print -delete

echo "======================================"
echo " CLEANUP COMPLETED SUCCESSFULLY"
echo " Finished: $(date)"
echo "======================================"
