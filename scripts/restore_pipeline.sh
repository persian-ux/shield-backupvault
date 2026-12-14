#!/bin/bash

set -Eeuo pipefail
umask 077

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

ENCRYPTED_DIR="$PROJECT_DIR/staging/encrypted"
RESTORE_DIR="$PROJECT_DIR/staging/restored"
LOG_DIR="$PROJECT_DIR/logs"

mkdir -p "$ENCRYPTED_DIR" "$RESTORE_DIR" "$LOG_DIR"

TIMESTAMP=$(date +"%Y-%m-%d_%H-%M-%S")
LOG_FILE="$LOG_DIR/restore_${TIMESTAMP}.log"

exec > >(tee -a "$LOG_FILE") 2>&1

DB_CREATED=0
RESTORE_SUCCESS=0
TARGET_DB=""

handle_error() {
    local exit_code="$1"
    local line_number="$2"

    trap - ERR

    echo ""
    echo "ERROR: Restore failed at line $line_number."
    echo "Exit code: $exit_code"

    if (( DB_CREATED == 1 && RESTORE_SUCCESS == 0 )); then
        echo "Rolling back database created by this restore..."

        if sudo mysql -e "DROP DATABASE IF EXISTS \`$TARGET_DB\`;"; then
            echo "ROLLBACK SUCCESSFUL: Incomplete database removed."
        else
            echo "WARNING: Automatic rollback failed."
            echo "Inspect database manually: $TARGET_DB"
        fi
    fi

    echo "Restore failed: $(date)"
    echo "Log: $LOG_FILE"

    exit "$exit_code"
}

trap 'handle_error "$?" "$LINENO"' ERR

echo "======================================"
echo " SHIELD BACKUPVAULT - RESTORE PIPELINE"
echo " Started: $(date)"
echo "======================================"

# Validate arguments
if [[ $# -ne 2 ]]; then
    echo "Usage: $0 <backup-file.sql.enc> <target-database>"
    exit 1
fi

BACKUP_FILE="$1"
TARGET_DB="$2"

if [[ ! "$BACKUP_FILE" =~ ^[A-Za-z0-9._-]+\.sql\.enc$ ]]; then
    echo "ERROR: Invalid backup filename."
    exit 1
fi

if [[ ! "$TARGET_DB" =~ ^[A-Za-z][A-Za-z0-9_]{0,63}$ ]]; then
    echo "ERROR: Invalid database name."
    exit 1
fi

if [[ "$TARGET_DB" == "shield_demo" ]]; then
    echo "ERROR: Restoring directly into shield_demo is blocked."
    exit 1
fi

for cmd in mc python3 sudo mysql sed grep; do
    command -v "$cmd" >/dev/null || {
        echo "ERROR: Required command not found: $cmd"
        exit 1
    }
done

ENCRYPTED_PATH="$ENCRYPTED_DIR/$BACKUP_FILE"
SQL_FILE="$RESTORE_DIR/${BACKUP_FILE%.enc}"
IMPORT_FILE="$RESTORE_DIR/${TARGET_DB}_import_$(date +%Y%m%d_%H%M%S)_$$.sql"

# Never overwrite existing plaintext recovery files.
if [[ -e "$SQL_FILE" ]]; then
    echo "ERROR: Restore file already exists: $SQL_FILE"
    exit 1
fi

echo "[1/6] Checking remote backup..."

mc stat "local/shield-backups/$BACKUP_FILE"

echo "[2/6] Downloading encrypted backup..."

mc cp "local/shield-backups/$BACKUP_FILE" "$ENCRYPTED_PATH"

if [[ ! -s "$ENCRYPTED_PATH" ]]; then
    echo "ERROR: Downloaded backup is missing or empty."
    exit 1
fi

echo "[3/6] Decrypting backup..."

python3 "$PROJECT_DIR/scripts/decrypt_backup.py" "$BACKUP_FILE"

if [[ ! -s "$SQL_FILE" ]] || ! grep -q "CREATE TABLE" "$SQL_FILE"; then
    echo "ERROR: Decrypted SQL validation failed."
    exit 1
fi

echo "[4/6] Preparing isolated database restore..."

sed -E '/^CREATE DATABASE /d; /^USE /d' \
    "$SQL_FILE" > "$IMPORT_FILE"

chmod 600 "$IMPORT_FILE"

if [[ ! -s "$IMPORT_FILE" ]] || ! grep -q "CREATE TABLE" "$IMPORT_FILE"; then
    echo "ERROR: Prepared SQL validation failed."
    exit 1
fi

echo "[5/6] Creating isolated database..."

EXISTING_DB=$(sudo mysql -Nse \
    "SELECT SCHEMA_NAME FROM INFORMATION_SCHEMA.SCHEMATA WHERE SCHEMA_NAME='$TARGET_DB';")

if [[ -n "$EXISTING_DB" ]]; then
    echo "ERROR: Database '$TARGET_DB' already exists."
    echo "Nothing was overwritten."
    exit 1
fi

sudo mysql -e \
    "CREATE DATABASE \`$TARGET_DB\` CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;"

DB_CREATED=1

echo "Importing SQL backup..."

sudo mysql "$TARGET_DB" < "$IMPORT_FILE"

echo "Verifying restored database..."

TABLE_COUNT=$(sudo mysql -Nse \
    "SELECT COUNT(*) FROM INFORMATION_SCHEMA.TABLES WHERE TABLE_SCHEMA='$TARGET_DB';")

if [[ ! "$TABLE_COUNT" =~ ^[0-9]+$ ]] || (( TABLE_COUNT < 1 )); then
    echo "ERROR: No tables found after restoration."
    false
fi

echo "[6/6] Restore verification completed."

RESTORE_SUCCESS=1

echo "======================================"
echo " RESTORE COMPLETED SUCCESSFULLY"
echo " Target database: $TARGET_DB"
echo " Restored tables: $TABLE_COUNT"
echo " Decrypted SQL: $SQL_FILE"
echo " Prepared SQL: $IMPORT_FILE"
echo " Finished: $(date)"
echo " Log: $LOG_FILE"
echo "======================================"
