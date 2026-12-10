#!/bin/bash
# verify.sh - Verifikasi integritas arsip backup menggunakan SHA-256
# Penggunaan:
#   ./scripts/verify.sh <file_arsip> [file_checksum]
# File checksum default: <file_arsip>.sha256
# Format checksum mengikuti keluaran sha256sum.
#
# Exit status:
#   0 = Checksum cocok (arsip utuh)
#   2 = Parameter salah atau file tidak ditemukan/tidak dapat dibaca
#   4 = Checksum berbeda atau format checksum tidak valid

if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
    echo "Penggunaan: $0 <file_arsip> [file_checksum]" >&2
    exit 2
fi

ARSIP="$1"
FILE_CHECKSUM="${2:-$1.sha256}"

if [ ! -f "$ARSIP" ] || [ ! -r "$ARSIP" ]; then
    echo "ERROR: File arsip tidak ditemukan atau tidak dapat dibaca: $ARSIP" >&2
    exit 2
fi

if [ ! -f "$FILE_CHECKSUM" ] || [ ! -r "$FILE_CHECKSUM" ]; then
    echo "ERROR: File checksum tidak ditemukan atau tidak dapat dibaca: $FILE_CHECKSUM" >&2
    exit 2
fi

CHECKSUM_HARAPAN=$(awk 'NR==1 {print tolower($1)}' "$FILE_CHECKSUM")

if ! echo "$CHECKSUM_HARAPAN" | grep -Eq '^[a-f0-9]{64}$'; then
    echo "ERROR: Format checksum tidak valid pada $FILE_CHECKSUM" >&2
    echo "HASIL: GAGAL"
    exit 4
fi

if ! OUTPUT_HASH=$(sha256sum -- "$ARSIP"); then
    echo "ERROR: Gagal menghitung checksum arsip." >&2
    exit 2
fi

CHECKSUM_AKTUAL="${OUTPUT_HASH%% *}"

echo "Arsip: $ARSIP"
echo "SHA-256 yang diharapkan: $CHECKSUM_HARAPAN"
echo "SHA-256 aktual:          $CHECKSUM_AKTUAL"

if [ "$CHECKSUM_HARAPAN" = "$CHECKSUM_AKTUAL" ]; then
    echo "BERHASIL: Integritas arsip telah diverifikasi."
    echo "HASIL: OK"
    exit 0
else
    echo "ERROR: Verifikasi integritas arsip gagal!" >&2
    echo "HASIL: GAGAL"
    exit 4
fi
