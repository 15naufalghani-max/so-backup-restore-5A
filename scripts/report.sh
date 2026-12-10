#!/usr/bin/env bash
set -u

# report.sh - Membuat laporan hasil backup dan verifikasi checksum.
# Pemakaian: ./scripts/report.sh &lt;archive_file&gt; &lt;checksum_file&gt;
# Exit code: 0 = laporan valid
#            2 = parameter salah
#            4 = verifikasi gagal

if [ "$#" -ne 2 ]; then
    echo "Pemakaian: $0 <archive_file> <checksum_file>" >&2
    exit 2
fi

ARCHIVE="$1"
CHECKSUM_FILE="$2"

REPORT_DIR="${REPORT_DIR:-output}"
REPORT_FILE="$REPORT_DIR/laporan.txt"
TEMP_FILE="$REPORT_FILE.tmp"

VERIFY_SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/verify.sh"

REPORT_LABEL="${REPORT_LABEL:-HASIL BACKUP}"
BACKUP_TIME="$(date '+%Y-%m-%d %H:%M:%S %Z')"

if ! mkdir -p "$REPORT_DIR"; then
    echo "ERROR: Tidak bisa membuat direktori laporan." >&2
    exit 1
fi

# Jalankan verifikasi checksum.
if [ -x "$VERIFY_SCRIPT" ]; then
    VERIFY_OUTPUT=$("$VERIFY_SCRIPT" "$ARCHIVE" "$CHECKSUM_FILE" 2>&1)
    VERIFY_EXIT=$?
else
    VERIFY_OUTPUT="ERROR: Script verifikasi tidak ditemukan."
    VERIFY_EXIT=3
fi

if [ "$VERIFY_EXIT" -eq 0 ]; then
    VERIFY_STATUS="VALID"
else
    VERIFY_STATUS="TIDAK VALID / GAGAL"
fi

# Tulis laporan ke file sementara terlebih dahulu.
{
    echo "======================================"
    echo "LAPORAN BACKUP"
    echo "Jenis laporan: $REPORT_LABEL"
    echo "======================================"
    echo "Waktu backup: $BACKUP_TIME"
    echo "Nama arsip: $(basename "$ARCHIVE")"
    echo "Lokasi arsip: $ARCHIVE"
    echo "File checksum: $CHECKSUM_FILE"
    echo "Hasil verifikasi: $VERIFY_STATUS"
    echo ""
    echo "Detail verifikasi:"
    echo "$VERIFY_OUTPUT"
    echo "======================================"
} > "$TEMP_FILE" || {
    rm -f "$TEMP_FILE"
    echo "ERROR: Gagal menulis laporan sementara." >&2
    exit 1
}

# Pindahkan file sementara menjadi laporan final.
if ! mv -f "$TEMP_FILE" "$REPORT_FILE"; then
    rm -f "$TEMP_FILE"
    echo "ERROR: Gagal menyimpan laporan." >&2
    exit 1
fi

echo "Laporan berhasil dibuat: $REPORT_FILE"
echo "Hasil verifikasi: $VERIFY_STATUS"

if [ "$VERIFY_EXIT" -ne 0 ]; then
    exit 4
fi

exit 0
