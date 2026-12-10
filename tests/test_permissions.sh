#!/usr/bin/env bash

# Automated test for backup access permissions

BACKUP_DIR="/tmp/backup-access-demo"
BACKUP_FILE="$BACKUP_DIR/backup-dummy.txt"

PASS=0
FAIL=0

check_test() {
    local description="$1"
    local expected="$2"
    local actual="$3"

    if [ "$expected" -eq "$actual" ]; then
        echo "PASS: $description"
        PASS=$((PASS + 1))
    else
        echo "FAIL: $description (expected=$expected, actual=$actual)"
        FAIL=$((FAIL + 1))
    fi
}

echo "=== BACKUP ACCESS PERMISSION TEST ==="

# Test read access
sudo -u backupuser cat "$BACKUP_FILE" >/dev/null 2>&1
check_test "backupuser can read" 0 $?

sudo -u backupreader cat "$BACKUP_FILE" >/dev/null 2>&1
check_test "backupreader can read" 0 $?

sudo -u outsider cat "$BACKUP_FILE" >/dev/null 2>&1
check_test "outsider cannot read" 1 $?

# Test write access
sudo -u backupuser test -w "$BACKUP_FILE"
check_test "backupuser can write" 0 $?

sudo -u backupreader test -w "$BACKUP_FILE"
check_test "backupreader cannot write" 1 $?

sudo -u outsider test -r "$BACKUP_FILE"
check_test "outsider cannot read" 1 $?

echo "=============================="
echo "Passed: $PASS"
echo "Failed: $FAIL"

if [ "$FAIL" -eq 0 ]; then
    echo "RESULT: ALL TESTS PASSED"
    exit 0
else
    echo "RESULT: SOME TESTS FAILED"
    exit 1
fi
