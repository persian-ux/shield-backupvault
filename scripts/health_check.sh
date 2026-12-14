#!/bin/bash

set -Eeuo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

LOG_DIR="$PROJECT_DIR/logs"
LOG_FILE="$LOG_DIR/health_check.log"

mkdir -p "$LOG_DIR"

umask 077

exec > >(tee -a "$LOG_FILE") 2>&1

ERRORS=0

echo "======================================"
echo " SHIELD BACKUPVAULT - HEALTH CHECK"
echo " Started: $(date)"
echo "======================================"

check_service() {
    local service="$1"

    if systemctl is-active --quiet "$service"; then
        echo "[PASS] $service is running"
    else
        echo "[FAIL] $service is not running"
        ERRORS=$((ERRORS + 1))
    fi
}

echo ""
echo "[1] Checking services..."

check_service mysql
check_service minio
check_service cron

echo ""
echo "[2] Checking MinIO connection..."

if mc ready local >/dev/null 2>&1; then
    echo "[PASS] MinIO is ready"
else
    echo "[FAIL] MinIO is not reachable"
    ERRORS=$((ERRORS + 1))
fi

echo ""
echo "[3] Checking backup bucket..."

if mc ls local/shield-backups/ >/dev/null 2>&1; then
    echo "[PASS] Backup bucket is accessible"
else
    echo "[FAIL] Backup bucket is unavailable"
    ERRORS=$((ERRORS + 1))
fi

echo ""
echo "[4] Checking latest remote backup..."

LATEST_BACKUP=$(
    mc ls local/shield-backups/ 2>/dev/null |
    awk '{print $NF}' |
    grep -E '\.sql\.enc$' |
    sort |
    tail -n 1 || true
)

if [[ -n "$LATEST_BACKUP" ]]; then
    echo "[PASS] Latest backup: $LATEST_BACKUP"
else
    echo "[FAIL] No encrypted backup found"
    ERRORS=$((ERRORS + 1))
fi

echo ""
echo "[5] Checking disk space..."

AVAILABLE_PERCENT=$(df -P "$PROJECT_DIR" | awk 'NR==2 {gsub("%","",$5); print 100-$5}')

if (( AVAILABLE_PERCENT >= 15 )); then
    echo "[PASS] Available disk space: ${AVAILABLE_PERCENT}%"
else
    echo "[FAIL] Low disk space: ${AVAILABLE_PERCENT}%"
    ERRORS=$((ERRORS + 1))
fi

echo ""
echo "[6] Checking encryption key..."

KEY_FILE="$PROJECT_DIR/secrets/backup.key"

if [[ -f "$KEY_FILE" && $(stat -c%s "$KEY_FILE") -eq 32 ]]; then
    echo "[PASS] AES-256 key exists and has valid length"
else
    echo "[FAIL] Encryption key missing or invalid"
    ERRORS=$((ERRORS + 1))
fi

echo ""
echo "======================================"

if (( ERRORS == 0 )); then
    echo " SYSTEM HEALTH: ALL CHECKS PASSED"
else
    echo " SYSTEM HEALTH: $ERRORS CHECK(S) FAILED"
fi

echo " Finished: $(date)"
echo " Log: $LOG_FILE"
echo "======================================"

exit "$ERRORS"
