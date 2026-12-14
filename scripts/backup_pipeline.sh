
#!/bin/bash

set -Eeuo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

LOG_DIR="$PROJECT_DIR/logs"
mkdir -p "$LOG_DIR"

TIMESTAMP=$(date +"%Y-%m-%d_%H-%M-%S")
LOG_FILE="$LOG_DIR/backup_${TIMESTAMP}.log"

exec > >(tee -a "$LOG_FILE") 2>&1

echo "======================================"
echo " SHIELD BACKUPVAULT - BACKUP PIPELINE"
echo " Started: $(date)"
echo "======================================"

# Check required commands
for cmd in mysqldump python3 mc rsync tar; do
    command -v "$cmd" >/dev/null || {
        echo "ERROR: $cmd is not installed."
        exit 1
    }
done

# Step 1: MySQL backup
echo "[1/6] Creating MySQL backup..."

BACKUP_OUTPUT="$("$PROJECT_DIR/scripts/database_backup.sh")"
echo "$BACKUP_OUTPUT"

BACKUP_FILE=$(printf '%s\n' "$BACKUP_OUTPUT" |
    sed -n 's/^File: //p' | tail -n 1)

if [[ -z "$BACKUP_FILE" || ! -f "$BACKUP_FILE" ]]; then
    echo "ERROR: Backup file not found."
    exit 1
fi

# Step 2: Encryption
echo "[2/6] Encrypting database backup..."

python3 "$PROJECT_DIR/scripts/encrypt_backup.py" "$BACKUP_FILE"

ENCRYPTED_FILE="$PROJECT_DIR/staging/encrypted/$(basename "$BACKUP_FILE").enc"

if [[ ! -s "$ENCRYPTED_FILE" ]]; then
    echo "ERROR: Encrypted backup not found."
    exit 1
fi

# Step 3: Upload to MinIO
echo "[3/6] Uploading encrypted backup to MinIO..."

mc cp "$ENCRYPTED_FILE" local/shield-backups/

# Step 4: Verify upload
echo "[4/6] Verifying uploaded backup..."

mc stat "local/shield-backups/$(basename "$ENCRYPTED_FILE")"

# Step 5: Website backup
echo "[5/6] Backing up website files..."

bash "$PROJECT_DIR/scripts/website_backup.sh"

# Step 6: Cleanup
echo "[6/6] Cleaning old backups..."

bash "$PROJECT_DIR/scripts/cleanup.sh"

echo "======================================"
echo " BACKUP PIPELINE COMPLETED SUCCESSFULLY"
echo " Finished: $(date)"
echo " Log: $LOG_FILE"
echo "======================================"

