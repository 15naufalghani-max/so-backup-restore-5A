
# Analisis dan Implementasi Khansa

## 1. Verifikasi Integritas Arsip Backup

Verifikasi integritas arsip backup dilakukan menggunakan algoritma SHA-256 untuk memastikan bahwa file arsip tidak mengalami perubahan sejak checksum dibuat.

Proses verifikasi dilakukan melalui script `scripts/verify.sh`.

## 2. Mekanisme Verifikasi

Proses verifikasi integritas arsip dilakukan melalui tahapan berikut:

1. Menerima path file arsip dan file checksum sebagai parameter.
2. Memeriksa keberadaan dan hak akses baca terhadap kedua file.
3. Membaca nilai checksum yang tersimpan pada file checksum.
4. Memvalidasi format checksum agar terdiri dari 64 karakter hexadecimal.
5. Menghitung checksum aktual menggunakan `sha256sum`.
6. Membandingkan checksum aktual dengan checksum yang tersimpan.
7. Menampilkan hasil verifikasi beserta exit status.

Exit status digunakan untuk menunjukkan hasil proses verifikasi:

- `0`: Checksum cocok dan integritas arsip terverifikasi.
- `2`: Parameter salah atau file tidak ditemukan/tidak dapat dibaca.
- `4`: Checksum berbeda atau format checksum tidak valid.

## 3. Hasil Pengujian

Pengujian dilakukan secara langsung menggunakan script `scripts/verify.sh` dengan file arsip dummy.

### A. Skenario Positif

File arsip dan file checksum memiliki nilai SHA-256 yang sesuai.

Hasil:
- Checksum aktual cocok dengan checksum yang diharapkan.
- Pesan: `BERHASIL: Integritas arsip telah diverifikasi.`
- Exit status: `0`.
- Status pengujian: Berhasil.

### B. Skenario Negatif

Isi file arsip diubah setelah checksum dibuat sehingga nilai SHA-256 aktual berbeda dari checksum yang tersimpan.

Hasil:
- Checksum aktual berbeda dengan checksum yang diharapkan.
- Pesan: `ERROR: Verifikasi integritas arsip gagal!`
- Exit status: `4`.
- Status pengujian: Berhasil, karena perubahan arsip berhasil terdeteksi.

Kedua pengujian berhasil dilakukan secara langsung menggunakan `scripts/verify.sh`. Bukti hasil pengujian disimpan dalam `evidence/khansa_verify_test.txt`.

## 4. Proteksi Akses Backup

Proteksi akses backup bertujuan membatasi akses terhadap file dan direktori backup agar hanya pengguna yang memiliki izin yang dapat mengaksesnya.

Pembatasan akses dilakukan melalui pengaturan permission serta kepemilikan pengguna dan grup pada sistem Linux.

Pengujian proteksi akses perlu memastikan bahwa pengguna yang memiliki izin dapat mengakses backup, sedangkan pengguna yang tidak memiliki izin tidak dapat mengaksesnya.

## 5. Kesimpulan

Implementasi verifikasi SHA-256 berhasil mendeteksi kesesuaian maupun perubahan isi arsip backup. Pengujian positif menghasilkan exit status `0`, sedangkan pengujian negatif menghasilkan exit status `4`.

Hasil tersebut menunjukkan bahwa script verifikasi integritas arsip telah berjalan sesuai harapan. Pengujian proteksi akses backup masih perlu dilengkapi untuk memastikan pembatasan akses berdasarkan permission dan kepemilikan pengguna maupun grup.

