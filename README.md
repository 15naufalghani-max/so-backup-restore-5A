# Otomasi Backup & Pemulihan Data di Linux

**Proyek 5A | Kelompok 6 | Kelas SI-PBI | MK Sistem Operasi & Praktikum Sistem Operasi**

Sistem berbasis shell script untuk memvalidasi sumber data, membuat arsip backup `.tar.gz`, memverifikasi integritasnya dengan SHA-256, dan memulihkannya kembali. Proses backup dilindungi lock (`flock`), permission backup diatur lewat user dan group, dan laporan backup diuji dengan Docker (bind mount read-only).

## Anggota dan Pembagian Pekerjaan

| No | Anggota | NIM | Pekerjaan | Berkas utama |
|:--:|---|---|---|---|
| 1 | Adiva Mayyadah Putri Praset | 2510512111 | Validasi sumber dan parameter | `scripts/validate_input.sh`, `tests/test_validasi.sh` |
| 2 | Ahmad Nafis Ridho | 2510512048 | Pembuatan arsip `.tar.gz` dan pengamatan CPU/memori | `scripts/archive.sh`, `tests/uji_archive.sh` |
| 3 | Khansa Khayyira K. | 2510512059 | Verifikasi integritas dan pembatasan akses | `scripts/verify.sh`, `scripts/set_backup_permissions.sh`, `config/backup-permissions.conf` |
| 4 | Muhammad Naufal Ghani | 2510512072 | Pemulihan data (restore) | `scripts/restore.sh`, `tests/test_restore.sh` |
| 5 | Rania Lionar | 2510512085 | Lock, log, laporan, dan Docker | `scripts/backup.sh`, `scripts/report.sh`, `tests/test_backup.sh` |

Perubahan dari tiap branch diintegrasikan ke `main` lewat pull request. Ringkasan kontribusi per anggota ada di `PORTOFOLIO.md`.

## Lingkungan

- Ubuntu 26.04 LTS di atas WSL2, tanpa desktop
- Bash, GNU `tar`, `gzip`, `sha256sum`, `flock`
- Docker (image `alpine:3.22`) untuk uji bind mount read-only

## Struktur Repository

```
.
├── README.md
├── PORTOFOLIO.md
├── scripts/     # validate_input, archive, verify, restore, backup (orchestrator), report, set_backup_permissions
├── config/      # backup-permissions.conf (user, group, mode akses backup)
├── tests/       # pengujian otomatis positif dan negatif
├── docs/        # analisis konsep SO per anggota dan kasus uji restore
├── evidence/    # bukti keluaran terminal
└── .gitignore
```

## Cara Menjalankan

```bash
# 0. Ambil repository dan beri izin eksekusi (sekali saja)
git clone git@github.com:adivamay/so-backup-restore-5A.git
cd so-backup-restore-5A
chmod +x scripts/*.sh tests/*.sh

# 1. Backup lengkap (validasi + lock + arsip + checksum + laporan)
./scripts/backup.sh <direktori_sumber> <direktori_tujuan>

# 2. Langkah satuan
./scripts/validate_input.sh <direktori_sumber>
./scripts/archive.sh <direktori_sumber> <direktori_tujuan>
./scripts/verify.sh <arsip.tar.gz>
./scripts/restore.sh <arsip.tar.gz> <direktori_restore> [berkas_checksum]
```

Contoh dengan data dummy:

```bash
mkdir -p /tmp/sumber_uji && echo "data dummy" > /tmp/sumber_uji/a.txt
./scripts/backup.sh /tmp/sumber_uji /tmp/tujuan_uji; echo "exit: $?"
./scripts/verify.sh /tmp/tujuan_uji/backup_*.tar.gz; echo "exit: $?"
./scripts/restore.sh /tmp/tujuan_uji/backup_*.tar.gz /tmp/hasil_restore; echo "exit: $?"
cat output/laporan.txt
```

Arsip diberi nama `backup_YYYYMMDD_HHMMSS.tar.gz` dan checksum-nya disimpan di `<arsip>.sha256` pada direktori yang sama. Log ada di `logs/`, laporan ada di `output/laporan.txt`.

## Kode Exit Status

| Kode | Arti | Dipakai oleh |
|:--:|---|---|
| 0 | Sukses | semua script |
| 1 | Kesalahan umum: parameter kurang, nama arsip sudah ada, `tar`/`mv` gagal | `backup.sh`, `archive.sh`, `restore.sh` |
| 2 | Sumber/parameter tidak valid (tidak ada, bukan direktori, tidak terbaca, kosong) | `validate_input.sh`, `archive.sh`, `verify.sh`, `restore.sh`, `report.sh` |
| 3 | Direktori tujuan tidak ada atau tidak bisa ditulis | `backup.sh`, `archive.sh`, `restore.sh` |
| 4 | Verifikasi checksum gagal | `verify.sh`, `report.sh`, `backup.sh` |
| 5 | Arsip rusak atau berbahaya, restore ditolak | `restore.sh` |
| 6 | Ditolak karena lock sedang dipegang proses lain | `backup.sh` |

Setiap jenis kegagalan punya kode berbeda, sehingga penyebab masalah terbaca langsung dari exit status.

## Pengujian

Jalankan semua suite sekaligus:

```bash
./tests/jalankan_semua_uji.sh | tee evidence/uji_final_$(whoami).txt
# Tambahkan --permissions bila akun backupuser, backupreader, outsider sudah disiapkan
```

Atau satu per satu:

| Suite | Perintah | Skenario |
|---|---|---|
| Validasi | `bash tests/test_validasi.sh` | sumber valid (exit 0); tidak ada, kosong, tanpa parameter (exit 2) |
| Arsip | `bash tests/uji_archive.sh` | arsip terbentuk dan isinya sesuai; tujuan tidak bisa ditulis (exit 3); sumber tidak ada (exit 2) |
| Verifikasi | `bash tests/test_verify.sh` | checksum cocok (exit 0); isi arsip diubah (exit 4) |
| Restore | `bash tests/test_restore.sh` | hasil identik dengan sumber (`diff -r`); arsip rusak atau berbahaya ditolak (exit 5) |
| Backup dan lock | `bash tests/test_backup.sh` | dua backup bersamaan, proses kedua ditolak (exit 6) |
| Permission | `bash tests/test_permissions.sh` | operator baca-tulis, reader hanya baca, outsider ditolak (butuh `sudo`) |

Beberapa skenario permission hanya berarti bila dijalankan sebagai akun biasa. Akun `root` melewati pemeriksaan izin, sehingga skenario itu dilewati otomatis.

### Uji lock (dua proses bersamaan)

```bash
BACKUP_TEST_DELAY=10 ./scripts/backup.sh /tmp/sumber_uji /tmp/tujuan_uji &
sleep 1
./scripts/backup.sh /tmp/sumber_uji /tmp/tujuan_uji; echo "exit proses kedua: $?"   # 6
wait
```

### Uji Docker (bind mount read-only)

```bash
sha256sum output/laporan.txt                                        # checksum sebelum
docker run --rm -v "$PWD/output/laporan.txt:/data/laporan.txt:ro" alpine:3.22 cat /data/laporan.txt; echo "exit baca: $?"   # 0
docker run --rm -v "$PWD/output/laporan.txt:/data/laporan.txt:ro" alpine:3.22 sh -c 'echo x >> /data/laporan.txt'; echo "exit tulis: $?"   # 1 (Read-only file system)
sha256sum output/laporan.txt                                        # checksum sesudah, harus sama
```

Kontrol: bind mount tanpa `:ro` pada salinan berkas berhasil menulis (exit 0) dan mengubah checksum. Bukti ada di `evidence/docker_readonly_rania.txt`.

## Pembatasan Akses Backup

`config/backup-permissions.conf` mendefinisikan user (`backupuser`), group (`backup-access`), direktori demo (`/tmp/backup-access-demo`), dan mode (direktori 750, berkas 640). `scripts/set_backup_permissions.sh` menerapkannya dan harus dijalankan dengan `sudo`. Hasilnya: pemilik membaca dan menulis, anggota group hanya membaca, pengguna lain ditolak. Bukti ada di `evidence/permission_test.txt`.

## Dokumentasi dan Bukti

| Berkas | Isi |
|---|---|
| `docs/analisis-adiva.md` | validasi sumber, permission direktori (700/704/701) |
| `docs/analisis-nafis.md` | arsip, pipa `tar`→`gzip`, CPU dan memori pada dua beban |
| `docs/analisis-khansa.md` | verifikasi SHA-256 dan proteksi akses |
| `docs/analisis-naufal.md`, `docs/kasus-uji-restore.md` | restore, TC-R1 sampai TC-R8, CPU dan memori |
| `docs/analisis-rania.md` | lock `flock`, critical section, deadlock, log, laporan, Docker |
| `evidence/` | keluaran terminal asli dari setiap pengujian |

## Keterbatasan yang Diketahui

- Tidak ada `fsync`, sehingga data belum dijamin tersimpan di disk fisik saat listrik mati mendadak.
- `trap` tidak menangkap `SIGKILL`, jadi berkas `.partial` atau direktori sementara bisa tertinggal bila proses dimatikan paksa.
- Belum ada pengecekan sisa kapasitas disk sebelum backup atau restore.
- Checksum disimpan di samping arsip. Pihak yang bisa mengubah arsip juga bisa mengubah checksum, jadi akses direktori backup harus dibatasi.
- Uji beban pada `/tmp` yang berupa `tmpfs` (RAM) tidak mewakili latensi disk fisik.

## Catatan

Seluruh pengujian memakai data dummy di VM Linux, tanpa rekayasa keluaran. Repository tidak berisi password, token, private key, maupun berkas VM.
