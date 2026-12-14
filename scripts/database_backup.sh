#!/bin/bash

set -Eeuo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BACKUP_DIR="$PROJECT_DIR/staging/database"

DATABASE="shield_demo"
TIMESTAMP=$(date +"%Y-%m-%d_%H-%M-%S")

BACKUP_FILE="$BACKUP_DIR/${DATABASE}_${TIMESTAMP}.sql"
TEMP_FILE="$BACKUP_DIR/.${DATABASE}_${TIMESTAMP}.tmp"

mkdir -p "$BACKUP_DIR"
umask 077

echo "Starting MySQL database backup..."

cleanup() {
    rm -f "$TEMP_FILE"
}

trap cleanup EXIT

if mysqldump \
    --login-path=shield-backup \
    --no-tablespaces \
    --single-transaction \
    --routines \
    --triggers \
    --events \
    --databases "$DATABASE" > "$TEMP_FILE"; then

    if [[ -s "$TEMP_FILE" ]] &&
       grep -q "CREATE TABLE" "$TEMP_FILE"; then

        mv "$TEMP_FILE" "$BACKUP_FILE"

        echo "Backup completed successfully!"
        echo "File: $BACKUP_FILE"
        echo "Size: $(du -h "$BACKUP_FILE" | cut -f1)"
    else
        echo "ERROR: Backup validation failed."
        exit 1
    fi
else
    echo "ERROR: MySQL backup failed."
    exit 1
fi
