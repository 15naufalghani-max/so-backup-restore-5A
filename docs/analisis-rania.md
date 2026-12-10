# Analisis Backup, Lock, Logging, dan Laporan (Rania)

## Identitas
Nama: Rania Lionar
Bagian: Backup, Lock, Logging, dan Laporan
Project: so-backup-restore-5A

## 1. Integrasi Backup
File `scripts/backup.sh` berfungsi sebagai orchestrator yang
mengatur keseluruhan proses backup.

Alur proses:
1. Memeriksa jumlah parameter sumber dan tujuan.
2. Membuat direktori log.
3. Mengambil lock menggunakan `flock`.
4. Memvalidasi direktori sumber melalui `validate_input.sh`.
5. Membuat dan memvalidasi direktori tujuan.
6. Menjalankan `archive.sh` untuk membuat arsip.
7. Memastikan arsip dan file checksum tersedia.
8. Menjalankan `report.sh` untuk membuat laporan dan verifikasi.
9. Mencatat hasil proses ke log.

Script mengembalikan exit code sesuai hasil proses:
- 0: Backup berhasil.
- 1: Kesalahan umum atau proses backup gagal.
- 2: Direktori sumber tidak valid atau parameter validasi sumber gagal.
- 3: Direktori tujuan tidak valid.
- 4: Verifikasi checksum gagal.
- 6: Backup lain sedang berjalan.

## 2. Lock Mechanism
Mekanisme lock menggunakan `flock` dengan mode non-blocking
(`flock -n`) agar hanya satu proses backup yang dapat berjalan
dalam satu waktu.

Lock diambil sebelum proses validasi dan dipertahankan selama
pipeline backup berlangsung, termasuk pembuatan arsip dan laporan.
Jika proses lain sedang memegang lock, proses berikutnya ditolak
dengan exit code 6.

Penggunaan `flock` lebih aman daripada PID file sederhana karena
kernel mengelola file descriptor dan melepaskan lock ketika proses
berakhir atau file descriptor ditutup. Dengan demikian, lock tidak
bergantung pada penghapusan PID file secara manual.

### Critical Section
Critical section dimulai ketika proses berhasil memperoleh lock
dan berakhir ketika proses backup selesai atau keluar.

Bagian ini mencakup:
- Validasi sumber dan tujuan.
- Pembuatan arsip.
- Pembuatan checksum.
- Pembuatan laporan dan verifikasi.

Seluruh pipeline dilindungi agar dua proses tidak mengubah hasil
backup dan laporan secara bersamaan.

### Analisis Deadlock
Implementasi saat ini hanya menggunakan satu lock file untuk
mengatur proses backup. Tidak ada pengambilan beberapa lock secara
bersarang, sehingga risiko circular wait atau deadlock sangat kecil.

Jika nantinya sistem menggunakan lebih dari satu lock, urutan
pengambilan lock harus dibuat konsisten dan setiap lock harus
dilepaskan setelah bagian kritis selesai.

## 3. Logging
Aktivitas backup dicatat ke folder `logs` dengan nama file
berdasarkan tanggal.

Informasi yang dicatat meliputi:
- Waktu aktivitas.
- Level log (INFO atau ERROR).
- Process ID (PID).
- Pesan aktivitas.

Logging digunakan untuk membantu pelacakan proses, mengetahui
tahapan yang berhasil, dan mengidentifikasi penyebab kegagalan.

## 4. Backup Report dan Verifikasi
Script `scripts/report.sh` membuat laporan di
`output/laporan.txt`.

Informasi laporan meliputi:
- Waktu backup.
- Nama dan lokasi arsip.
- File checksum yang digunakan.
- Hasil verifikasi integritas arsip.
- Detail keluaran proses verifikasi.

Verifikasi dilakukan melalui `scripts/verify.sh` menggunakan
SHA-256.

Laporan ditulis terlebih dahulu ke file sementara, kemudian
dipindahkan menggunakan `mv` ke file laporan final. Cara ini
mengurangi risiko laporan final berisi data setengah tertulis.

Jika verifikasi gagal, laporan tetap dibuat dengan status
TIDAK VALID / GAGAL dan `report.sh` mengembalikan exit code 4.

## 5. Docker Read-Only Testing
Pengujian menggunakan image Docker `alpine:3.22` dengan file
aktual `output/laporan.txt` sebagai bind mount.

### Pengujian Read-Only
File di-mount menggunakan opsi `:ro`.

Hasil:
- Container berhasil membaca laporan.
- Percobaan menulis ditolak dengan pesan
  `Read-only file system`.
- Exit code penulisan: 1.
- Checksum sebelum dan sesudah tetap sama.

### Control Test
Salinan laporan di-mount tanpa opsi `:ro`.

Hasil:
- Container berhasil menulis ke file.
- Exit code penulisan: 0.
- Checksum berubah setelah penulisan.

Perbandingan ini menunjukkan bahwa opsi read-only mencegah
container mengubah file yang di-mount.

Bukti disimpan di `evidence/docker_readonly_rania.txt`.

## 6. Automated Testing
Pengujian otomatis dilakukan melalui `tests/test_backup.sh`.

Lima skenario yang diuji:
1. Backup berhasil: exit code 0.
2. Sumber tidak valid: exit code 2.
3. Tujuan tidak valid: exit code 3.
4. Parameter kosong: exit code 1.
5. Backup bersamaan: proses pertama exit code 0 dan proses kedua
   exit code 6.

Hasil pengujian terakhir:
- PASS: 5.
- FAIL: 0.

Pengujian tambahan pada `report.sh` juga dilakukan dengan
memodifikasi salinan arsip. Verifikasi mendeteksi checksum yang
tidak sesuai, laporan tetap dibuat, dan exit code yang dihasilkan
adalah 4.

## 7. Testing Evidence
Bukti pekerjaan Rania disimpan di folder `evidence`:
- `uji_backup_rania.txt`: pengujian backup, validasi, checksum,
  parameter, dan konkurensi.
- `docker_readonly_rania.txt`: pengujian Docker read-only dan
  control test.
- `uji_lock.txt`: bukti pengujian mekanisme lock.
- `log_contoh.txt`: contoh hasil logging.
