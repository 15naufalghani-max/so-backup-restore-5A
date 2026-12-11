#!/usr/bin/env bash
# scripts/archive.sh - Membuat arsip backup .tar.gz bertimestamp beserta checksum SHA-256
# Pemakaian: ./scripts/archive.sh <direktori_sumber> <direktori_tujuan>
# stdout saat sukses: path lengkap arsip .tar.gz (satu baris)
# Exit status:
#   0 = sukses
#   1 = parameter salah, arsip sudah ada, atau kegagalan tar/mv/checksum
#   2 = direktori sumber tidak valid / tidak dapat dibaca
#   3 = direktori tujuan tidak valid, tidak dapat ditulis, atau berada di dalam sumber
set -uo pipefail

LOG="${LOG:-logs/backup.log}"

log() {
    local msg
    msg="$(date '+%F %T') [archive] $*"
    mkdir -p -- "$(dirname -- "$LOG")" 2>/dev/null
    printf '%s\n' "$msg" >> "$LOG" 2>/dev/null
    printf '%s\n' "$msg" >&2
}

# 1. Validasi jumlah parameter -> exit 1
if [ "$#" -ne 2 ] || [ -z "$1" ] || [ -z "$2" ]; then
    echo "Pemakaian: $0 <direktori_sumber> <direktori_tujuan>" >&2
    exit 1
fi

SUMBER_INPUT="$1"
TUJUAN_INPUT="$2"

# 2. Validasi direktori sumber -> exit 2
if [ ! -d "$SUMBER_INPUT" ] || [ ! -r "$SUMBER_INPUT" ] || [ ! -x "$SUMBER_INPUT" ]; then
    log "GAGAL: sumber tidak tersedia atau tidak dapat dibaca: $SUMBER_INPUT"
    exit 2
fi

SUMBER_ABS="$(cd -- "$SUMBER_INPUT" 2>/dev/null && pwd -P)" || {
    log "GAGAL: tidak dapat mengakses direktori sumber: $SUMBER_INPUT"
    exit 2
}

if [ "$SUMBER_ABS" = "/" ]; then
    log "GAGAL: direktori root (/) tidak diperbolehkan sebagai sumber backup"
    exit 2
fi

# 3. Validasi direktori tujuan -> exit 3
if [ ! -d "$TUJUAN_INPUT" ] || [ ! -w "$TUJUAN_INPUT" ] || [ ! -x "$TUJUAN_INPUT" ]; then
    log "GAGAL: tujuan tidak tersedia atau tidak dapat ditulis: $TUJUAN_INPUT"
    exit 3
fi

TUJUAN_ABS="$(cd -- "$TUJUAN_INPUT" 2>/dev/null && pwd -P)" || {
    log "GAGAL: tidak dapat mengakses direktori tujuan: $TUJUAN_INPUT"
    exit 3
}

# 4. Pastikan tujuan tidak sama dengan atau berada di dalam sumber -> exit 3
case "$TUJUAN_ABS" in
    "$SUMBER_ABS"|"$SUMBER_ABS"/*)
        log "GAGAL: direktori tujuan tidak boleh sama dengan atau berada di dalam sumber ($TUJUAN_ABS)"
        exit 3
        ;;
esac

# 5. Siapkan nama arsip bertimestamp dan tolak jika sudah ada -> exit 1
NAMA="backup_$(date +%Y%m%d_%H%M%S).tar.gz"
ARSIP="$TUJUAN_ABS/$NAMA"
PARTIAL="$ARSIP.partial"
CHECKSUM="$ARSIP.sha256"
CHECKSUM_PARTIAL="$CHECKSUM.partial"

if [ -e "$ARSIP" ] || [ -e "$PARTIAL" ] || [ -e "$CHECKSUM" ]; then
    log "GAGAL: berkas arsip sudah ada (menolak penimpaan): $ARSIP"
    exit 1
fi

# Pastikan berkas sementara selalu dibersihkan jika proses gagal/terhenti
cleanup() {
    rm -f -- "$PARTIAL" "$CHECKSUM_PARTIAL"
}
trap cleanup EXIT

# 6. Buat arsip ke berkas .partial dengan path relatif (-C), lalu mv atomik
PARENT_DIR="$(dirname -- "$SUMBER_ABS")"
BASE_NAME="$(basename -- "$SUMBER_ABS")"

if ! tar -czf "$PARTIAL" -C "$PARENT_DIR" -- "$BASE_NAME"; then
    log "GAGAL: tar mengembalikan error saat mengarsipkan $SUMBER_ABS"
    exit 1
fi

if ! mv -n -- "$PARTIAL" "$ARSIP" || [ -e "$PARTIAL" ] || [ ! -f "$ARSIP" ]; then
    log "GAGAL: tidak dapat memindahkan arsip sementara ke $ARSIP"
    exit 1
fi

# 7. Buat berkas .sha256 melalui berkas sementara (cd dulu agar hanya nama file yang tercatat)
if ! ( cd -- "$TUJUAN_ABS" && sha256sum -- "$NAMA" > "$NAMA.sha256.partial" ); then
    log "GAGAL: pembuatan checksum gagal untuk $ARSIP"
    rm -f -- "$ARSIP"
    exit 1
fi

if ! mv -f -- "$CHECKSUM_PARTIAL" "$CHECKSUM"; then
    log "GAGAL: gagal menyimpan berkas checksum $CHECKSUM"
    rm -f -- "$ARSIP"
    exit 1
fi

trap - EXIT
log "OK: arsip=$ARSIP checksum=$CHECKSUM"
printf '%s\n' "$ARSIP"
exit 0
