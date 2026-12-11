# Portofolio Individu — Proyek Akhir Sistem Operasi

## 1. Identitas
* **Nama:** Muhammad Naufal Ghani
* **NIM:** 2510512072
* **Kelompok / Kelas:** Kelompok 6 / Kelas SI-PBI
* **Pilihan Proyek:** 5A — Sistem Otomasi Backup dan Pemulihan Data Linux

## 2. Asal Proyek
* **Repository Utama Kelompok:** `[https://github.com/adivamayy/so-backup-restore-5A]`
* **Anggota Kelompok:**
  1. Adiva Mayyadah Putri Praset — Validasi sumber dan parameter
  2. Ahmad Nafis Ridho — Pembuatan arsip backup
  3. Khansa — Verifikasi integritas data dan proteksi akses
  4. Muhammad Naufal Ghani — Pemulihan data (*restore*)
  5. Rania Lionar — Lock (`flock`), logging, laporan, dan pengujian Docker

## 3. Kontribusi Pribadi
Bertanggung jawab penuh atas perancangan, implementasi, pengujian otomatis, dan analisis sistem operasi pada komponen **Pemulihan Data (*Restore*)**:
* Mengembangkan `scripts/restore.sh` (gerbang validasi parameter/izin, verifikasi integritas melalui `verify.sh`, inspeksi struktur arsip `tar -tzf` anti-*path traversal*, ekstraksi ke direktori sementara dengan `--no-same-owner`, pembersihan otomatis via `trap`, serta publikasi atomik melalui `mv`).
* Mengembangkan `tests/make_fixtures_restore.sh` untuk membangkitkan data uji deterministik (arsip valid, arsip terpotong dengan checksum lama/baru, arsip tanpa checksum, serta arsip dengan *path traversal* dan *absolute path*).
* Mengembangkan `tests/test_restore.sh` untuk pengujian otomatis skenario TC-R1 hingga TC-R8 dan menyimpan buktinya pada `evidence/restore_uji.txt`.
* Menyusun dokumentasi analisis konsep sistem operasi pada `docs/analisis-naufal.md`.

## 4. Bukti Kontribusi Git
* **Branch Kerja:** `fitur/restore`, `docs/kerangka-analisis-naufal`
* **Pull Request / Commit Acuan di Repo Utama:**
  * PR #3 — Implementasi awal `scripts/restore.sh` dan skrip *fixture* (`https://github.com/adivamayy/so-backup-restore-5A/pull/3`)
  * PR #8 — Penambahan variasi arsip korup dan pengujian otomatis TC-R1..R8 (`https://github.com/adivamayy/so-backup-restore-5A/pull/8`)
* **Berkas Terkait:** `scripts/restore.sh`, `tests/make_fixtures_restore.sh`, `tests/test_restore.sh`, `evidence/restore_uji.txt`, `docs/analisis-naufal.md`

## 5. Skenario Individu (Positif & Negatif)
* **Tujuan:** Memastikan arsip backup hanya dipulihkan ke direktori tujuan apabila lolos verifikasi integritas SHA-256 dan struktur arsipnya aman, serta menolak arsip bermasalah tanpa menyisakan berkas korup.
* **Prasyarat & Cara Menjalankan:** Jalankan `bash tests/test_restore.sh` pada lingkungan Linux (non-root untuk menguji TC-R6).
* **Ringkasan Kasus Uji:**
  * **TC-R1 (Positif):** Memulihkan `valid.tar.gz` ke direktori uji -> `exit 0`, hasil identik 100% dengan sumber (`diff -r`).
  * **TC-R2 (Negatif - Integritas):** Memulihkan arsip korup dengan checksum lama -> ditolak `exit 5`, tujuan tetap kosong.
  * **TC-R3 (Negatif - Struktur Stream):** Memulihkan arsip korup yang checksum-nya dihitung ulang -> lolos `verify.sh`, namun ditolak `tar -tzf` (`exit 5`), tujuan kosong.
  * **TC-R4 (Negatif - Tanpa Checksum):** Memulihkan arsip tanpa berkas `.sha256` -> ditolak `exit 5`.
  * **TC-R5a/b (Negatif - Parameter/Berkas):** Parameter kurang atau berkas arsip tidak ada -> ditolak `exit 2`.
  * **TC-R6 (Negatif - Proteksi Izin):** Direktori tujuan tanpa izin tulis (`chmod a-w`) pada akun non-root -> ditolak `exit 3`.
  * **TC-R7a/b (Negatif - Keamanan Path):** Arsip memuat entri `../` atau awalan `/` -> ditolak `exit 5` sebelum ekstraksi.
  * **TC-R8 (Positif - Kontrak Integrasi):** Memulihkan arsip yang baru dibuat langsung oleh `scripts/archive.sh` -> `exit 0`, hasil identik (`diff -r`).

## 6. Analisis Konsep Sistem Operasi
* **Sistem Berkas & I/O:** `tar -xzf` menjalankan `gzip` sebagai *child process* terhubung *pipe* dan menulis ke *page cache* kernel. Ekstraksi dilakukan ke direktori sementara `.restore_tmp.XXXXXX` pada *filesystem* yang sama dengan tujuan akhir agar `mv` mengeksekusi sistem call `rename(2)` secara atomik.
* **Proteksi:** Validasi hak tulis direktori tujuan sebelum ekstraksi, inspeksi daftar anggota arsip untuk memblokir *path traversal* (`..`) dan *absolute path* (`/`), serta penggunaan `--no-same-owner` agar kepemilikan berkas mengikuti pengguna yang menjalankan pemulihan.
* **Manajemen Proses & Signal:** `restore.sh` memanggil `verify.sh` sebagai *child process*, memetakan `$?` menjadi kode keluar terstandar (`exit 5`), dan memasang `trap ... EXIT` untuk menjamin pembersihan direktori sementara saat terjadi kesalahan.
* **Sinkronisasi, Deadlock, & Penjadwalan (Analisis Jujur):** `restore.sh` tidak menggunakan `flock` karena penulisan dilakukan ke direktori unik berbasis *timestamp* dan PID (`restore_YYYYMMDD_HHMMSS_$$`) sehingga bebas kondisi balap (*race condition*) dan bebas *deadlock*. Penjadwalan proses sepenuhnya diserahkan kepada penjadwal CPU kernel.

## 7. Kendala dan Penyelesaian
1. **Perbedaan Izin Eksekusi (`+x`) Antar-Branch:** Beberapa skrip di branch `main` kehilangan bit executable sehingga pemanggilan langsung gagal dengan `Permission denied`. *Penyelesaian:* Memanggil `verify.sh` dan skrip uji secara eksplisit menggunakan `bash "$SCRIPT"`.
2. **Deteksi Arsip Terpotong yang Memiliki Checksum Baru:** Pengujian menunjukkan `sha256sum` tetap lolos jika penyerang menghitung ulang hash arsip yang rusak. *Penyelesaian:* Menambahkan gerbang kedua menggunakan `tar -tzf` untuk memvalidasi keutuhan struktur aliran *gzip* sebelum ekstraksi dimulai.
3. **Keterbatasan `trap` terhadap `SIGKILL` & `fsync`:** Sinyal `kill -9` tidak dapat ditangkap `trap` dan skrip belum memanggil `sync`/`fsync` untuk kegagalan daya mendadak; hal ini dicatat secara jujur sebagai batasan sistem.

## 8. Refleksi
* **Hal yang Sudah Dikuasai:** Pemahaman praktis mengenai operasi atomik `rename(2)` pada satu *filesystem*, pemisahan aliran `stdout` dan `stderr` dalam rekayasa shell script, pengelolaan *exit status*, serta perancangan skenario uji negatif yang deterministik.
* **Hal yang Masih Perlu Dipelajari:** Pengukuran profil beban memori/I/O tingkat kernel secara mendalam dan penerapan mekanisme pembatasan kuota ukuran ekstraksi (*anti zip-bomb*) sebelum proses dekompresi dijalankan.
