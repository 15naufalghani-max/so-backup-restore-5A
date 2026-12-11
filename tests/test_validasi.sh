#!/usr/bin/env bash
# tests/test_validasi.sh - Pengujian otomatis scripts/validate_input.sh (Adiva)
# Pemakaian : ./tests/test_validasi.sh
# Exit      : 0 jika semua skenario lulus, 1 jika ada yang gagal
# Opsional  : V-5 (akun berbeda) berjalan bila akun "penguji" ada dan sudo tersedia;
#             jika tidak, V-5 dilewati (bukti manual: evidence/mhs1_akun_berbeda.txt).
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1

S="scripts/validate_input.sh"
T="$(mktemp -d)" || exit 1
export LOG_FILE="$T/validasi.log"      # log uji tidak mengotori logs/ proyek
trap 'chmod -R u+rwx "$T" 2>/dev/null; rm -rf -- "$T"' EXIT

mkdir "$T/ada_isi" "$T/kosong" "$T/tertutup"
echo "dummy" > "$T/ada_isi/a.txt"
echo "dummy" > "$T/tertutup/b.txt"
echo "bukan direktori" > "$T/berkas_biasa.txt"
chmod 700 "$T/tertutup"

lulus=0; gagal=0; lewat=0

# cek <id> <exit_diharapkan> <deskripsi> <perintah...>
cek() {
    local id="$1" want="$2" desk="$3"; shift 3
    local out got
    out="$("$@" 2>&1)"; got=$?
    if [ "$got" -eq "$want" ]; then
        echo "LULUS : $id $desk (exit $got)"; lulus=$((lulus + 1))
    else
        echo "GAGAL : $id $desk (diharapkan $want, didapat $got)"
        echo "        keluaran: $out"; gagal=$((gagal + 1))
    fi
}

echo "== Pengujian validate_input.sh =="
cek V-1 0 "(+) sumber valid dan berisi"          "$S" "$T/ada_isi"
cek V-2 2 "(-) sumber tidak ada"                 "$S" "$T/tidak_ada"
cek V-3 2 "(-) sumber kosong"                    "$S" "$T/kosong"
cek V-4 2 "(-) tanpa parameter"                  "$S"
cek V-6 2 "(-) sumber bukan direktori"           "$S" "$T/berkas_biasa.txt"
cek V-7 2 "(-) parameter berlebih (2 argumen)"   "$S" "$T/ada_isi" "$T/kosong"

# V-5: akun berbeda. Hanya bermakna bila bukan root, dan akun penguji tersedia.
if [ "$(id -u)" -ne 0 ] && id penguji >/dev/null 2>&1 && sudo -n -u penguji true 2>/dev/null; then
    chmod 755 "$T"      # agar penguji bisa melintasi direktori induk
    cp "$S" "$T/validate_copy.sh" && chmod 755 "$T/validate_copy.sh"   # home pemilik bisa saja tertutup untuk penguji
    cek V-5 2 "(-) mode 700 ditolak untuk akun penguji" sudo -n -u penguji env LOG_FILE=/dev/null "$T/validate_copy.sh" "$T/tertutup"
else
    echo "LEWAT : V-5 (butuh akun non-root 'penguji' dan sudo tanpa password; lihat evidence/mhs1_akun_berbeda.txt)"
    lewat=$((lewat + 1))
fi

# Pemeriksaan log: kegagalan harus tercatat
if grep -q "\[ERROR\]" "$LOG_FILE" 2>/dev/null && grep -q "\[INFO\]" "$LOG_FILE" 2>/dev/null; then
    echo "LULUS : V-8 log mencatat INFO (sukses) dan ERROR (gagal)"; lulus=$((lulus + 1))
else
    echo "GAGAL : V-8 log tidak memuat INFO/ERROR yang diharapkan"; gagal=$((gagal + 1))
fi

echo "== RINGKASAN: $lulus lulus, $gagal gagal, $lewat dilewati =="
[ "$gagal" -eq 0 ]
