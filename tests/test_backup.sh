#!/usr/bin/env bash

# Automated test untuk backup.sh - Rania

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BACKUP_SCRIPT="$SCRIPT_DIR/scripts/backup.sh"

TEST_DIR="$(mktemp -d)"
SOURCE_DIR="$TEST_DIR/source"
DEST_DIR="$TEST_DIR/archives"
LOG_DIR="$TEST_DIR/logs"
REPORT_DIR="$TEST_DIR/reports"

mkdir -p "$SOURCE_DIR" "$DEST_DIR" "$LOG_DIR" "$REPORT_DIR"
echo "File untuk automated test backup." > "$SOURCE_DIR/contoh.txt"

trap 'kill "$FIRST_PID" 2>/dev/null || true; rm -rf "$TEST_DIR"' EXIT

PASS=0
FAIL=0

run_case() {
    local name="$1"
    local expected="$2"
    shift 2

    "$@" > "$TEST_DIR/test_output.log" 2>&1
    local actual=$?

    if [ "$actual" -eq "$expected" ]; then
        echo "PASS: $name (exit code $actual)"
        PASS=$((PASS + 1))
    else
        echo "FAIL: $name (expected $expected, got $actual)"
        cat "$TEST_DIR/test_output.log"
        FAIL=$((FAIL + 1))
    fi
}

# 1. Backup berhasil
run_case "Backup berhasil" 0 \
    env LOCK_FILE="$TEST_DIR/success.lock" \
    LOG_DIR="$LOG_DIR" REPORT_DIR="$REPORT_DIR" \
    "$BACKUP_SCRIPT" "$SOURCE_DIR" "$DEST_DIR"

# 2. Direktori sumber tidak ditemukan
run_case "Sumber tidak valid" 2 \
    env LOCK_FILE="$TEST_DIR/source.lock" \
    LOG_DIR="$LOG_DIR" REPORT_DIR="$REPORT_DIR" \
    "$BACKUP_SCRIPT" "$TEST_DIR/tidak_ada" "$DEST_DIR"

# 3. Tujuan berupa file, bukan direktori
touch "$TEST_DIR/tujuan_file"
run_case "Tujuan tidak valid" 3 \
    env LOCK_FILE="$TEST_DIR/dest.lock" \
    LOG_DIR="$LOG_DIR" REPORT_DIR="$REPORT_DIR" \
    "$BACKUP_SCRIPT" "$SOURCE_DIR" "$TEST_DIR/tujuan_file"

# 4. Parameter kosong
run_case "Parameter kosong" 1 "$BACKUP_SCRIPT"

# 5. Dua proses backup berjalan bersamaan
env LOCK_FILE="$TEST_DIR/concurrent.lock" \
    LOG_DIR="$LOG_DIR" REPORT_DIR="$REPORT_DIR" \
    BACKUP_TEST_DELAY=6 \
    "$BACKUP_SCRIPT" "$SOURCE_DIR" "$DEST_DIR" \
    > "$TEST_DIR/first.log" 2>&1 &
FIRST_PID=$!

# Tunggu sampai proses pertama benar-benar mendapatkan lock.
for i in {1..50}; do
    if grep -q "Lock berhasil didapat" "$TEST_DIR/first.log" 2>/dev/null; then
        break
    fi
    sleep 0.1
done

env LOCK_FILE="$TEST_DIR/concurrent.lock" \
    LOG_DIR="$LOG_DIR" REPORT_DIR="$REPORT_DIR" \
    "$BACKUP_SCRIPT" "$SOURCE_DIR" "$DEST_DIR" \
    > "$TEST_DIR/second.log" 2>&1
SECOND_EXIT=$?

wait "$FIRST_PID"
FIRST_EXIT=$?
FIRST_PID=""

if [ "$FIRST_EXIT" -eq 0 ] && [ "$SECOND_EXIT" -eq 6 ]; then
    echo "PASS: Backup bersamaan (first=$FIRST_EXIT, second=$SECOND_EXIT)"
    PASS=$((PASS + 1))
else
    echo "FAIL: Backup bersamaan (first=$FIRST_EXIT, second=$SECOND_EXIT)"
    cat "$TEST_DIR/first.log"
    cat "$TEST_DIR/second.log"
    FAIL=$((FAIL + 1))
fi

echo
echo "HASIL PENGUJIAN"
echo "PASS: $PASS"
echo "FAIL: $FAIL"

if [ "$FAIL" -eq 0 ]; then
    echo "SEMUA PENGUJIAN BERHASIL."
    exit 0
else
    echo "ADA PENGUJIAN YANG GAGAL."
    exit 1
fi
