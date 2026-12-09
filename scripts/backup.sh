#!/usr/bin/env bash
set -u

# backup.sh - Orchestrator backup
# Bagian Rania: lock, logging, dan integrasi proses backup.
# Pemakaian: ./scripts/backup.sh <direktori_sumber> <direktori_tujuan>

if [ "$#" -ne 2 ]; then
    echo "Pemakaian: $0 <sumber> <tujuan>" >&2
    exit 1
fi

LOCK_FILE="${LOCK_FILE:-/tmp/backup-5A.lock}"
LOG_DIR="${LOG_DIR:-logs}"
REPORT_DIR="${REPORT_DIR:-output}"

if ! mkdir -p "$LOG_DIR"; then
    echo "ERROR: Tidak bisa membuat direktori log." >&2
    exit 3
fi

LOG_DIR="$(realpath "$LOG_DIR")"
LOG_FILE="$LOG_DIR/backup_$(date +%Y%m%d).log"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

log() {
    local level="$1"
    shift
    printf '%s [%s] [pid %d] %s\n' \
        "$(date '+%F %T')" "$level" "$$" "$*" |
        tee -a "$LOG_FILE" >&2
}

# 1. Ambil lock sebelum proses backup dimulai.
exec 9>"$LOCK_FILE" || {
    log ERROR "Tidak bisa membuka lock file: $LOCK_FILE"
    exit 6
}

if ! flock -n 9; then
    log ERROR "Backup lain sedang berjalan."
    exit 6
fi

log INFO "Lock berhasil didapat."

# Jeda opsional untuk menguji proses bersamaan.
sleep "${BACKUP_TEST_DELAY:-0}"

SRC_INPUT="$1"
DEST_INPUT="$2"

# 2. Validasi direktori sumber.
if ! LOG_FILE="$LOG_FILE" "$SCRIPT_DIR/validate_input.sh" "$SRC_INPUT"; then
    log ERROR "Validasi direktori sumber gagal."
    exit 2
fi

SRC="$(realpath "$SRC_INPUT")"

# 3. Siapkan dan validasi direktori tujuan.
if ! mkdir -p "$DEST_INPUT"; then
    log ERROR "Tidak bisa membuat direktori tujuan: $DEST_INPUT"
    exit 3
fi

DEST="$(realpath "$DEST_INPUT")"

if [ ! -d "$DEST" ] || [ ! -w "$DEST" ]; then
    log ERROR "Direktori tujuan tidak bisa ditulis: $DEST"
    exit 3
fi

case "$DEST" in
    "$SRC"|"$SRC"/*)
        log ERROR "Direktori tujuan tidak boleh sama dengan atau berada di dalam sumber."
        exit 3
        ;;
esac

log INFO "Memulai backup: $SRC -> $DEST"

# 4. Jalankan archive.sh milik tim.
ARCHIVE_OUTPUT="$(LOG="$LOG_FILE" bash "$SCRIPT_DIR/archive.sh" "$SRC" "$DEST" 2>&1)"
ARCHIVE_EXIT=$?

if [ "$ARCHIVE_EXIT" -ne 0 ]; then
    printf '%s\n' "$ARCHIVE_OUTPUT" >&2
    log ERROR "Pembuatan arsip gagal dengan exit code $ARCHIVE_EXIT."

    case "$ARCHIVE_EXIT" in
        2) exit 2 ;;
        3) exit 3 ;;
        *) exit 1 ;;
    esac
fi

ARCHIVE="$(printf '%s\n' "$ARCHIVE_OUTPUT" | tail -n 1)"
CHECKSUM_FILE="$ARCHIVE.sha256"

if [ ! -f "$ARCHIVE" ] || [ ! -f "$CHECKSUM_FILE" ]; then
    log ERROR "Arsip atau file checksum tidak ditemukan."
    exit 1
fi

log INFO "Arsip berhasil dibuat: $ARCHIVE"
log INFO "Checksum berhasil dibuat: $CHECKSUM_FILE"

# 5. Buat laporan sekaligus verifikasi melalui report.sh.
if ! mkdir -p "$REPORT_DIR"; then
    log ERROR "Tidak bisa membuat direktori laporan."
    exit 1
fi

REPORT_DIR="$(realpath "$REPORT_DIR")"

if REPORT_DIR="$REPORT_DIR" "$SCRIPT_DIR/report.sh" "$ARCHIVE" "$CHECKSUM_FILE"; then
    log INFO "Laporan backup berhasil dibuat."
else
    REPORT_EXIT=$?
    log ERROR "Pembuatan laporan atau verifikasi gagal."

    if [ "$REPORT_EXIT" -eq 4 ]; then
        exit 4
    fi

    exit 1
fi

log INFO "Backup selesai."
exit 0
