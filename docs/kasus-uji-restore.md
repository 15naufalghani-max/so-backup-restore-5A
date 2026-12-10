# Kasus Uji Komponen Pemulihan Data (Restore)

* **Penanggung Jawab:** Muhammad Naufal Ghani (2510512072)
* **Komponen:** `scripts/restore.sh`
* **Skrip Otomasi & Fixture:** `tests/make_fixtures_restore.sh`, `tests/test_restore.sh`
* **Lokasi Bukti Eksekusi:** `evidence/restore_uji.txt`

## Ringkasan Skenario Pengujian

| ID | Jenis | Skenario & Kondisi Awal | Hasil Diharapkan | Exit | Status |
| :--- | :--- | :--- | :--- | :---: | :---: |
| **TC-R1** | Positif | Memulihkan `valid.tar.gz` beserta `.sha256` yang cocok ke direktori tujuan kosong yang dapat ditulis. | Arsip diekstrak ke `restore_<waktu>_<pid>` dan isi identik 100% (`diff -r`). | `0` | LULUS |
| **TC-R2** | Negatif | Memulihkan `rusak_checksum_lama.tar.gz` (arsip terpotong 50%, menggunakan checksum arsip asli). | Ditolak pada gerbang verifikasi SHA-256; direktori tujuan tetap kosong. | `5` | LULUS |
| **TC-R3** | Negatif | Memulihkan `rusak_checksum_baru.tar.gz` (arsip terpotong 50%, checksum dihitung ulang dari file rusak). | Lolos checksum, tetapi ditolak oleh `tar -tzf` karena stream gzip korup; tujuan tetap kosong. | `5` | LULUS |
| **TC-R4** | Negatif | Memulihkan `tanpa_checksum.tar.gz` (berkas `.sha256` tidak tersedia). | Ditolak sebelum ekstraksi; direktori tujuan tetap kosong. | `5` | LULUS |
| **TC-R5a** | Negatif | Memanggil `restore.sh` dengan path berkas arsip yang tidak ada. | Ditolak pada gerbang validasi parameter/arsip. | `2` | LULUS |
| **TC-R5b** | Negatif | Memanggil `restore.sh` tanpa argumen parameter. | Menampilkan pesan pemakaian ke `stderr` dan keluar dengan kode error parameter. | `2` | LULUS |
| **TC-R6** | Negatif | Menjalankan `restore.sh` sebagai akun non-root ke direktori tujuan tanpa izin tulis (`chmod a-w`). | Ditolak pada gerbang pengecekan izin tulis direktori tujuan. | `3` | LULUS |
| **TC-R7** | Negatif | Memulihkan `bahaya_pathabsolut.tar.gz` (checksum valid, tetapi memuat entri path absolut `/`). | Ditolak oleh filter path berbahaya sebelum ekstraksi; tujuan tetap kosong. | `5` | LULUS |
| **TC-R8** | Positif | Memulihkan arsip baru yang dibuat langsung oleh `scripts/archive.sh` (uji kontrak integrasi). | Arsip hasil `archive.sh` berhasil dipulihkan dan identik (`diff -r`). | `0` | LULUS |

## Detail Pembahasan & Pemulihan Kondisi Uji

* **Prosedur Pemulihan Kondisi Uji:** Seluruh skenario uji dijalankan di dalam direktori sementara (`mktemp -d`) dengan pengalihan `LOG_DIR` terpisah serta pembersihan otomatis melalui `trap 'chmod -R u+w "$OUT" 2>/dev/null; rm -rf -- "${OUT:?}"' EXIT`, sehingga tidak meninggalkan berkas sisa maupun mengotori log produksi.
* **Keterkaitan Konsep Sistem Operasi:** Pengujian TC-R1 membuktikan operasi publikasi atomik melalui `rename(2)` (`mv` pada satu *filesystem*), TC-R2 hingga TC-R4 membuktikan pertahanan berlapis integritas dan struktur aliran I/O, TC-R6 membuktikan penegakan proteksi akses berbasis izin direktori Linux, dan TC-R7 membuktikan mitigasi *path traversal* sebelum penulisan ke sistem berkas.
