#!/usr/bin/env bash
# tests/uji_archive.sh - Pengujian otomatis positif & negatif untuk scripts/archive.sh
# Pemakaian: ./tests/uji_archive.sh
# Exit status: 0 jika semua pengujian lulus, 1 jika ada yang gagal
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(dirname "$SCRIPT_DIR")"
ARCHIVE_SCRIPT="$REPO_DIR/scripts/archive.sh"

T="$(mktemp -d)" || exit 1
export LOG="$T/archive.log"

cleanup() {
    chmod -R u+w "$T" 2>/dev/null || true
    rm -rf -- "$T"
}
trap cleanup EXIT

# Siapkan data uji dummy (termasuk nama berspasi dan subfolder)
S="$T/dokumen_uji"
OUT_OK="$T/tujuan_ok"
OUT_RO="$T/tujuan_readonly"
mkdir -p "$S/sub" "$OUT_OK"
printf 'data uji arsip\n' > "$S/a.txt"
printf 'isi laporan dengan spasi\n' > "$S/laporan bulanan.txt"
printf 'isi subfolder\n' > "$S/sub/catatan.txt"

PASS=0
FAIL=0
SKIP=0

lulus() {
    echo "LULUS : $1"
    PASS=$((PASS + 1))
}

gagal() {
    echo "GAGAL : $1"
    FAIL=$((FAIL + 1))
}

jalankan() {
    local id="$1"
    local expected="$2"
    shift 2

    echo "=== $id (harapan exit $expected) ==="
    echo "\$ $*"
    "$@" > "$T/stdout.txt" 2> "$T/stderr.txt"
    local actual=$?

    [ -s "$T/stderr.txt" ] && cat "$T/stderr.txt"
    [ -s "$T/stdout.txt" ] && cat "$T/stdout.txt"
    echo "Exit status: $actual"

    if [ "$actual" -eq "$expected" ]; then
        lulus "$id exit status sesuai ($actual)"
    else
        gagal "$id (harapan $expected, dapat $actual)"
    fi
}

echo "=============================================="
echo "PENGUJIAN OTOMATIS scripts/archive.sh (NAFIS)"
echo "Waktu: $(date '+%F %T %Z')"
echo "=============================================="
echo

# TC-A1: Skenario positif - arsip terbentuk, isi sesuai (tar -tzf), checksum valid
jalankan "TC-A1 [Positif - Buat arsip valid]" 0 bash "$ARCHIVE_SCRIPT" "$S" "$OUT_OK"
ARSIP="$(cat "$T/stdout.txt")"

if [ -n "$ARSIP" ] && [ -f "$ARSIP" ] && [ -f "$ARSIP.sha256" ] && [ ! -e "$ARSIP.partial" ]; then
    lulus "TC-A1 arsip & checksum terbentuk, tidak ada .partial tersisa"
else
    gagal "TC-A1 berkas arsip/checksum tidak lengkap atau .partial masih ada"
fi

echo "--- Daftar isi arsip (tar -tzf) ---"
ISI_ARSIP="$(tar -tzf "$ARSIP" 2>&1)"
echo "$ISI_ARSIP"
if printf '%s\n' "$ISI_ARSIP" | grep -Fxq "dokumen_uji/a.txt" \
    && printf '%s\n' "$ISI_ARSIP" | grep -Fxq "dokumen_uji/laporan bulanan.txt" \
    && printf '%s\n' "$ISI_ARSIP" | grep -Fxq "dokumen_uji/sub/catatan.txt" \
    && ! printf '%s\n' "$ISI_ARSIP" | grep -Eq '^/'; then
    lulus "TC-A1 isi arsip sesuai sumber dan memakai path relatif"
else
    gagal "TC-A1 isi arsip tidak sesuai sumber atau mengandung path absolut"
fi

echo "--- Verifikasi checksum (sha256sum -c) ---"
if ( cd "$OUT_OK" && sha256sum -c "$(basename "$ARSIP").sha256" ); then
    lulus "TC-A1 verifikasi sha256sum -c berhasil (OK)"
else
    gagal "TC-A1 verifikasi sha256sum -c gagal"
fi
echo

# TC-A2: Skenario negatif utama - direktori tujuan read-only (tidak bisa ditulis)
if [ "$(id -u)" -eq 0 ]; then
    echo "=== TC-A2 [Negatif - Tujuan read-only] ==="
    echo "LEWATI: dijalankan sebagai root (root selalu bisa menulis); uji dengan akun biasa."
    SKIP=$((SKIP + 1))
else
    mkdir -p "$OUT_RO"
    chmod a-w "$OUT_RO"
    jalankan "TC-A2 [Negatif - Tujuan read-only]" 3 bash "$ARCHIVE_SCRIPT" "$S" "$OUT_RO"
    if [ -z "$(ls -A "$OUT_RO" 2>/dev/null)" ]; then
        lulus "TC-A2 direktori tujuan tetap bersih (tidak ada file sisa)"
    else
        gagal "TC-A2 ditemukan file sisa di tujuan read-only"
    fi
    chmod u+w "$OUT_RO"
fi
echo

# TC-A3: Skenario negatif - direktori tujuan tidak tersedia
jalankan "TC-A3 [Negatif - Tujuan tidak tersedia]" 3 bash "$ARCHIVE_SCRIPT" "$S" "$T/tujuan_tidak_ada"
echo

# TC-A4: Skenario negatif - direktori sumber tidak tersedia
jalankan "TC-A4 [Negatif - Sumber tidak tersedia]" 2 bash "$ARCHIVE_SCRIPT" "$T/sumber_tidak_ada" "$OUT_OK"
echo

# TC-A5: Skenario negatif - direktori tujuan berada di dalam sumber
jalankan "TC-A5 [Negatif - Tujuan di dalam sumber]" 3 bash "$ARCHIVE_SCRIPT" "$S" "$S/sub"
if ! ls "$S/sub"/backup_*.tar.gz >/dev/null 2>&1; then
    lulus "TC-A5 tidak ada arsip rekursif terbentuk di dalam sumber"
else
    gagal "TC-A5 arsip malah terbentuk di dalam sumber"
fi
echo

# TC-A6: Skenario negatif - jumlah parameter kurang
jalankan "TC-A6 [Negatif - Parameter kurang]" 1 bash "$ARCHIVE_SCRIPT" "$S"
echo

echo "=============================================="
echo "RINGKASAN: $PASS lulus, $FAIL gagal, $SKIP dilewati"
echo "=============================================="

[ "$FAIL" -eq 0 ]
