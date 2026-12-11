# PORTOFOLIO: Otomasi Backup & Pemulihan Data Linux (Proyek 5A)

**Kelompok 6 | Kelas SI-PBI | MK Sistem Operasi & Praktikum Sistem Operasi**
**Repository utama:** https://github.com/adivamayy/so-backup-restore-5A
**Commit acuan akhir (`main`):** `<isi hash dari: git rev-parse --short HEAD>`

> Berkas ini diisi oleh seluruh anggota. Bagian bertanda `<isi ...>` harus diganti dengan data asli masing-masing sebelum CP-4. Tautan fork dan hash commit harus bisa dibuka di GitHub.

## Ringkasan Proyek

Sistem shell script yang memvalidasi direktori sumber, membuat arsip `.tar.gz` bertimestamp lengkap dengan checksum SHA-256, memverifikasi integritasnya, dan memulihkannya ke direktori uji. Proses backup dikunci dengan `flock`, akses backup dibatasi lewat user dan group, dan laporan backup diuji dengan container Alpine 3.22 melalui bind mount read-only. Exit status berbeda untuk tiap jenis kegagalan (0, 1, 2, 3, 4, 5, 6), terdokumentasi di `README.md`.

## Peta Kontribusi

| Anggota | NIM | Komponen | Commit | Fork pribadi |
|---|---|---|---|---|
| Adiva Mayyadah P.P. | 2510512111 | Validasi sumber dan parameter | `8588f84`, `432b9e0` | `https://github.com/adivamayy/so-backup-restore-5A-adiva` |
| Ahmad Nafis Ridho | 2510512048 | Arsip `.tar.gz`, CPU/memori | `29635a4` | `<URL fork Nafis>` |
| Khansa Khayyira K. | 2510512059 | Verifikasi SHA-256, pembatasan akses | `f0973fd`, `4ae81ff` | `<URL fork Khansa>` |
| Muhammad Naufal Ghani | 2510512072 | Restore | `f834282` | `<URL fork Naufal>` |
| Rania Lionar | 2510512085 | Lock, log, laporan, Docker | `cb0ed48`, `126428a` | `<URL fork Rania>` |

## Skenario Uji Positif dan Negatif per Anggota

| Anggota | Skenario (+) | Skenario (−) | Bukti |
|---|---|---|---|
| Adiva | Sumber valid diterima, exit 0 | Sumber tidak ada, kosong, tanpa parameter, atau tidak terbaca oleh akun lain, exit 2 | `evidence/mhs1_*.txt` |
| Nafis | Arsip terbentuk, `tar -tzf` sesuai, `sha256sum -c` OK, exit 0 | Tujuan tidak bisa ditulis atau tidak ada, exit 3; sumber tidak ada, exit 2 | `evidence/archive_uji.txt`, `evidence/uji_beban_nafis.txt` |
| Khansa | Checksum cocok, exit 0 | Isi arsip diubah, FAILED, exit 4 | `evidence/khansa_verify_test.txt`, `evidence/permission_test.txt` |
| Naufal | Restore identik dengan sumber (`diff -r`), exit 0 | Arsip rusak atau berpath berbahaya ditolak, exit 5 | `evidence/restore_uji.txt` |
| Rania | Container membaca laporan lewat mount `:ro`, exit 0 | Backup kedua saat lock aktif ditolak, exit 6; tulis lewat mount `:ro` ditolak, exit 1 | `evidence/uji_lock.txt`, `evidence/docker_readonly_rania.txt` |

Uji tingkat kelompok: dua proses backup dijalankan bersamaan, proses kedua ditolak oleh lock (exit 6).

---

## Bagian Adiva Mayyadah Putri Prasetyo (2510512111)

**Peran:** validasi sumber dan parameter, analisis sistem berkas dan proteksi akses.

**Yang saya kerjakan**
- `scripts/validate_input.sh`: lima pemeriksaan berurutan (parameter, keberadaan, tipe direktori, izin baca dan telusur, tidak kosong), pesan galat ke `stderr`, pencatatan ke log, exit 2 untuk semua kegagalan sumber.
- `tests/test_validasi.sh`: satu skenario positif dan tiga negatif dengan data dummy di direktori sementara.
- Eksperimen permission direktori 700, 704, dan 701 dengan dua akun (`adivamay` dan `penguji`), tercatat di `evidence/mhs1_akun_berbeda.txt` dan `evidence/mhs1_perm_direktori.txt`.
- `docs/analisis-adiva.md`, `tests/jalankan_semua_uji.sh`, serta finalisasi `README.md` dan `PORTOFOLIO.md`.

**Konsep SO yang saya pelajari**
- Bit `r` dan `x` pada direktori punya fungsi berbeda. `r` membuka daftar nama, `x` membuka akses ke isi. Backup dengan `tar` memerlukan keduanya.
- Exit status adalah satu-satunya saluran balik dari proses anak ke proses induk, jadi kode yang berbeda per kegagalan membuat skrip bisa dirangkai dan diuji otomatis.
- Pemeriksaan izin di shell berlaku untuk pengguna efektif. Pengujian proteksi harus memakai akun non-root, karena `root` melewati pemeriksaan izin.
- Validasi tidak menghilangkan risiko TOCTOU. Lock hanya mencegah dua backup bersamaan, tidak mencegah proses lain mengubah sumber.

**Kendala dan perbaikan:** Saat memindahkan file dari Windows ke WSL, muncul file Zone.Identifier dan .save yang ikut terdeteksi Git. Saya tambahkan *:Zone.Identifier dan data/ ke .gitignore agar tidak ter-commit, lalu memeriksa git status dan git diff --stat sebelum commit.

**Tautan:** repo pribadi `https://github.com/adivamayy/so-backup-restore-5A-adiva` | branch feat/validasi dan fix/test-validasi| commit `8588f84`, `432b9e0`

---

## Bagian Ahmad Nafis Ridho (2510512048)

**Yang dikerjakan:** `scripts/archive.sh`, `tests/uji_archive.sh`, uji beban 10 MB dan 300 MB dengan `/usr/bin/time -v`.
**Refleksi:** `<diisi Nafis>`
**Fork:** `<URL fork Nafis>` | Commit: `29635a4`

## Bagian Khansa Khayyira K. (2510512059)

**Yang dikerjakan:** `scripts/verify.sh`, `tests/test_verify.sh`, `config/backup-permissions.conf`, `scripts/set_backup_permissions.sh`, `tests/test_permissions.sh`.
**Refleksi:** `<diisi Khansa>`
**Fork:** `<URL fork Khansa>` | Commit: `f0973fd`, `4ae81ff`

## Bagian Muhammad Naufal Ghani (2510512072)

**Yang dikerjakan:** `scripts/restore.sh`, `tests/test_restore.sh`, `tests/make_fixtures_restore.sh`, `docs/kasus-uji-restore.md`.
**Refleksi:** `<diisi Naufal>`
**Fork:** `<URL fork Naufal>` | Commit: `f834282`

## Bagian Rania Lionar (2510512085)

**Yang dikerjakan:** `scripts/backup.sh`, `scripts/report.sh`, `tests/test_backup.sh`, uji `flock`, log, dan uji Docker read-only.
**Refleksi:** `<diisi Rania>`
**Fork:** `<URL fork Rania>` | Commit: `cb0ed48`, `126428a`

---

## Pernyataan

Proyek dikerjakan secara berkelompok dengan kontribusi nyata masing-masing anggota. Seluruh pengujian dijalankan di VM Linux dengan data dummy tanpa rekayasa keluaran, dan sumber atau referensi pihak lain dicantumkan di setiap berkas analisis.
