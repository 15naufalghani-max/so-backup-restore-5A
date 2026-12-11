#!/usr/bin/env bash
# tests/jalankan_semua_uji.sh - Menjalankan seluruh pengujian otomatis proyek 5A
# Pemakaian : ./tests/jalankan_semua_uji.sh | tee evidence/uji_final_<nama>.txt
# Exit      : 0 jika semua suite lulus, 1 jika ada suite yang gagal
# Catatan   : tests/test_permissions.sh butuh akun backupuser/backupreader/outsider
#             dan sudo, jadi hanya dijalankan bila diminta: ./tests/jalankan_semua_uji.sh --permissions
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1

echo "=== UJI AKHIR PROYEK 5A ==="
echo "Waktu     : $(date '+%F %T %Z')"
echo "Pengguna  : $(id -un) (uid=$(id -u))"
echo "Kernel    : $(uname -r)"
echo "Commit    : $(git rev-parse --short HEAD 2>/dev/null || echo 'bukan repo git')"
echo

total=0; gagal=0
suite() {
    local nama="$1"; shift
    total=$((total + 1))
    echo "--- [$total] $nama"
    "$@"
    local rc=$?
    echo "--- exit suite: $rc"
    echo
    [ "$rc" -eq 0 ] || gagal=$((gagal + 1))
}

suite "Validasi sumber (Adiva)"        bash tests/test_validasi.sh
suite "Arsip (Nafis)"                  bash tests/uji_archive.sh
suite "Verifikasi checksum (Khansa)"   bash tests/test_verify.sh
suite "Restore (Naufal)"               bash tests/test_restore.sh
suite "Backup + lock (Rania)"          bash tests/test_backup.sh
if [ "${1:-}" = "--permissions" ]; then
    suite "Permission backup (Khansa)" bash tests/test_permissions.sh
fi

echo "=== RINGKASAN: $((total - gagal)) suite lulus, $gagal gagal dari $total ==="
[ "$gagal" -eq 0 ]
