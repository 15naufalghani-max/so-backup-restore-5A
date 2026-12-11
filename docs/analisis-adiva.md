# Analisis Konsep Sistem Operasi & Implementasi: Validasi Sumber dan Parameter

**Penanggung jawab:** Adiva Mayyadah Putri Praset (2510512111)
**Peran:** Anggota 1, validasi sumber dan parameter backup
**Kelompok:** Kelompok 6 | Kelas SI-PBI | Proyek 5A (*Sistem Otomasi Backup dan Pemulihan Data Linux*)
**Lingkungan uji:** Ubuntu 26.04.1 LTS pada WSL2, tanpa desktop

---

## 1. Ringkasan Implementasi (`scripts/validate_input.sh`)

Skrip `scripts/validate_input.sh` memeriksa direktori sumber sebelum proses backup dimulai. Tujuannya mencegah `archive.sh` bekerja pada sumber yang tidak ada, bukan direktori, tidak bisa dibaca, atau kosong. Skrip ini dipanggil oleh `scripts/backup.sh` setelah lock didapat.

- **Pemakaian:** `./scripts/validate_input.sh <direktori_sumber>`
- **Variabel:** `LOG_FILE` (bawaan `logs/validasi.log`, bisa ditimpa oleh `backup.sh`), `src` (parameter sumber).
- **Fungsi:** `log()` menulis baris berformat `tanggal jam [LEVEL] pesan` ke file log. `fail()` mencetak `ERROR: ...` ke `stderr`, mencatat ke log, lalu keluar dengan kode 2.
- **Keluaran:** pesan `OK: sumber valid (...)` ke `stdout` saat sukses. Semua pesan galat ke `stderr`.
- **Kode exit status:**
  - `0`: sumber valid.
  - `2`: parameter salah, sumber tidak ada, bukan direktori, tidak bisa dibaca atau ditelusuri, atau kosong.

### Urutan pemeriksaan

| No | Pemeriksaan | Perintah | Jika gagal |
|---:|---|---|---|
| 1 | Jumlah parameter tepat satu | `[ "$#" -eq 1 ]` | exit 2, pesan pemakaian |
| 2 | Path ada | `[ -e "$src" ]` | exit 2, "sumber tidak tersedia" |
| 3 | Path berupa direktori | `[ -d "$src" ]` | exit 2, "sumber bukan direktori" |
| 4 | Dapat dibaca dan ditelusuri | `[ -r ] && [ -x ]` | exit 2, "tidak dapat dibaca (permission)" |
| 5 | Tidak kosong | `[ -n "$(ls -A "$src")" ]` | exit 2, "sumber kosong" |

Urutan ini sengaja dari yang paling murah ke yang paling mahal. Pemeriksaan 5 menjalankan `ls` sebagai proses anak, jadi baru dikerjakan setelah semua pemeriksaan murah lolos. Pemeriksaan 4 juga harus mendahului pemeriksaan 5, sebab `ls -A` pada direktori yang tidak punya izin baca akan gagal dengan pesan yang membingungkan.

---

## 2. Analisis Konsep Sistem Operasi

### 2.1 Sistem Berkas dan Path

Direktori pada Linux adalah berkas khusus yang isinya daftar pasangan nama dan nomor inode. Karena itu `[ -e ]` dan `[ -d ]` pada dasarnya bertanya ke kernel lewat *system call* `stat`: apakah path bisa di-*resolve*, dan tipe inode-nya apa. Skrip memisahkan dua pertanyaan itu agar pesan galatnya spesifik. Path yang tidak ada dan path yang berupa berkas biasa adalah dua kesalahan berbeda, dan pengguna perlu tahu mana yang terjadi.

Skrip menerima path relatif maupun absolut. Resolusi path relatif terhadap *current working directory* proses dilakukan kernel. Normalisasi ke path absolut (`realpath`) dikerjakan oleh `backup.sh` setelah validasi lolos, supaya `archive.sh` menerima path yang tidak ambigu.

Pemeriksaan "tidak kosong" memakai `ls -A`, bukan `ls`. Opsi `-A` menampilkan berkas tersembunyi (awalan titik) tanpa menampilkan `.` dan `..`. Direktori yang hanya berisi `.env` atau `.config` tetap dianggap berisi data, dan memang harus ikut di-backup.

### 2.2 Proteksi: Permission Read dan Execute pada Direktori

Setiap inode menyimpan tiga kelompok bit `rwx` untuk pemilik (*user*), kelompok (*group*), dan pengguna lain (*other*). Pada direktori, bit-bit ini punya arti yang berbeda dari berkas biasa:

- `r` pada direktori mengizinkan membaca **daftar nama** isinya (`ls`).
- `x` pada direktori mengizinkan **melintasinya**: membuka berkas di dalamnya, atau `cd` ke dalamnya, jika nama berkasnya diketahui.
- `w` mengizinkan menambah, menghapus, dan mengganti nama entri (selama `x` juga ada).

`tar` perlu membaca daftar isi dan membuka tiap berkas, sehingga sumber backup membutuhkan `r` dan `x` sekaligus. Itu sebabnya `validate_input.sh` memeriksa `-r` dan `-x` bersama. Memeriksa `-r` saja akan meloloskan direktori bermode 704 yang daftar namanya terbaca tetapi isinya tidak bisa dibuka.

Skrip memakai `-r` dan `-x` milik shell, yang menguji izin untuk **pengguna efektif yang menjalankan skrip**, bukan untuk pemilik direktori. Hasil pengujian membuktikan hal ini (bagian 5): direktori yang sama ditolak untuk `penguji` dan diterima untuk pemiliknya.

### 2.3 Manajemen Proses dan Exit Status

Saat `backup.sh` memanggil `validate_input.sh`, bash membuat proses anak lewat `fork` lalu `exec`. Proses anak berjalan dengan PID sendiri, mewarisi *file descriptor* dan variabel lingkungan yang diekspor. Karena itu `backup.sh` bisa mengoper `LOG_FILE` ke skrip validasi lewat lingkungan:

```bash
LOG_FILE="$LOG_FILE" "$SCRIPT_DIR/validate_input.sh" "$SRC_INPUT"
```

Proses anak tidak bisa mengubah variabel milik induknya. Satu-satunya saluran balik adalah **exit status** (0 sampai 255) yang dibaca induk lewat `$?`. Itu sebabnya setiap jenis kegagalan di proyek ini diberi kode berbeda. Induk, atau skrip uji, bisa menentukan penyebabnya tanpa mengurai teks pesan galat. Validasi memakai kode 2 untuk semua kegagalan sumber, sedangkan penyebab rinci dibedakan lewat pesan di `stderr` dan baris di log.

### 2.4 I/O: Pembagian `stdout`, `stderr`, dan Log

Skrip memisahkan tiga jalur keluaran. Pesan sukses masuk `stdout`. Pesan galat masuk `stderr` (`>&2`) agar tidak tercampur bila `stdout` ditangkap skrip lain. Riwayat kejadian ditulis ke berkas log dengan mode *append* (`>>`), sehingga banyak pemanggilan menambah baris tanpa menimpa yang lama. Fungsi `log()` memanggil `mkdir -p` terlebih dahulu, jadi direktori log dibuat bila belum ada.

### 2.5 Sinkronisasi, Deadlock, dan Penjadwalan (Analisis Jujur)

- **Sinkronisasi:** `validate_input.sh` hanya membaca metadata dan tidak mengubah berkas apa pun, jadi ia tidak punya *critical section* sendiri. Skrip ini berjalan di dalam lock `flock` milik `backup.sh` (bagian Rania). Hasil validasi tetap bisa kedaluwarsa: antara pemeriksaan dan `tar`, pihak lain bisa menghapus atau mengosongkan sumber. Kondisi ini dikenal sebagai TOCTOU (*time of check to time of use*). Lock hanya mencegah dua backup berjalan bersamaan, tidak mencegah proses lain di luar proyek mengubah sumber. Jika sumber berubah setelah validasi, `archive.sh` memeriksanya lagi dan menolak dengan exit 2.
- **Deadlock:** skrip tidak memegang lock apa pun dan tidak menunggu sumber daya, jadi kondisi *hold and wait* dan *circular wait* tidak terjadi. Ini hasil analisis, bukan fitur deteksi di kode.
- **Penjadwalan:** eksekusi skrip dan proses anak `ls` diserahkan sepenuhnya ke *scheduler* kernel Linux. Skrip tidak mengatur prioritas maupun antrean.

---

## 3. Pengujian dan Pembahasan

Pengujian otomatis dijalankan lewat `tests/test_validasi.sh`. Skrip uji membuat data dummy di direktori sementara (`mktemp -d`) dan menghapusnya di akhir. Bukti keluaran ada di `evidence/mhs1_validasi_cp2.txt`.

| ID | Jenis | Skenario | Hasil diharapkan | Exit |
|---|---|---|---|---:|
| V-1 | Positif | Sumber berisi `a.txt`, dapat dibaca | `OK: sumber valid`, dicatat di log | 0 |
| V-2 | Negatif | Path sumber tidak ada | `ERROR: sumber tidak tersedia` | 2 |
| V-3 | Negatif | Direktori ada tetapi kosong | `ERROR: sumber kosong` | 2 |
| V-4 | Negatif | Dipanggil tanpa parameter | `ERROR: parameter salah. Pemakaian: ...` | 2 |
| V-5 | Negatif (akun berbeda) | Direktori mode 700 milik `adivamay`, diakses akun `penguji` | `ERROR: sumber tidak dapat dibaca (permission)` | 2 |

V-1 sampai V-4 tercatat di `evidence/mhs1_validasi_cp2.txt`. V-5 tercatat di `evidence/mhs1_akun_berbeda.txt`. Pengujian V-5 sengaja memakai akun non-root. Akun `root` melewati pemeriksaan izin di kernel (lewat *capability* `CAP_DAC_OVERRIDE`), sehingga skenario ini tidak akan menolak bila dijalankan sebagai `root`.

---

## 4. Hasil Eksperimen Permission Direktori

Pengujian dilakukan menggunakan dua akun Linux, yaitu `adivamay` sebagai pemilik direktori dan `penguji` sebagai pengguna berbeda. Bukti ada di `evidence/mhs1_perm_direktori.txt` dan `evidence/mhs1_akun_berbeda.txt`.

### A. Permission 700

Direktori `/tmp/uji_tertutup` diberi mode 700. Akun `penguji` tidak dapat mengaksesnya. Script validasi mencetak "sumber tidak dapat dibaca (permission)" dan keluar dengan status 2.

### B. Permission 704

Pengguna lain dapat membaca **daftar nama** berkas karena bit `r` untuk *other* menyala. Mereka tidak dapat membuka isi berkas karena bit `x` pada direktori tidak ada. Bukti: `ls` menampilkan `a.txt`, sedangkan `cat` pada berkas itu menghasilkan `Permission denied`.

### C. Permission 701

Pengguna lain tidak dapat menampilkan daftar isi direktori (`ls` ditolak, exit 2). Namun `cat` pada berkas dengan nama yang sudah diketahui berhasil (exit 0), karena bit `x` menyala dan izin berkasnya mengizinkan.

### Kesimpulan eksperimen

| Mode | `ls` oleh *other* | `cat` berkas bernama oleh *other* | Lolos `validate_input.sh` untuk *other* |
|---|---|---|---|
| 700 | ditolak | ditolak | tidak |
| 704 | berhasil | ditolak | tidak (`-x` gagal) |
| 701 | ditolak | berhasil | tidak (`-r` gagal) |

Bit `r` dan `x` pada direktori punya fungsi berbeda. Karena `tar` membutuhkan keduanya, skrip validasi menuntut keduanya.

---

## 5. Keterkaitan dengan Komponen Lain

- `backup.sh` (Rania) memanggil validasi di dalam lock, lalu memetakan kegagalannya ke exit 2.
- `archive.sh` (Nafis) melakukan pemeriksaan sumber sendiri (`-d`, `-r`, `-x`, bukan `/`). Pemeriksaan ganda ini disengaja: `archive.sh` bisa dipakai tanpa `backup.sh`, dan sumber bisa berubah di antara dua tahap.
- Konfigurasi akses backup (Khansa) menjaga sisi tujuan, yaitu siapa yang boleh membaca arsip. Validasi menjaga sisi sumber, yaitu apakah pengguna boleh membaca data yang akan di-backup.

---

## 6. Evaluasi dan Keterbatasan

Validasi sumber berjalan sesuai tujuan: parameter salah, path tidak ada, bukan direktori, tidak bisa diakses, dan kosong semuanya ditolak dengan exit 2 dan tercatat di log. Keterbatasan yang masih ada:

1. **TOCTOU:** hasil validasi bisa basi sebelum `tar` berjalan (lihat 2.5).
2. **Izin pada subdirektori dan berkas di dalam sumber tidak diperiksa.** Skrip hanya memeriksa direktori puncak. Berkas di dalamnya yang tidak bisa dibaca baru ketahuan saat `tar` berjalan.
3. **Symbolic link tidak ditangani khusus.** `-d` mengikuti symlink, sehingga symlink ke direktori dianggap valid.
4. **Satu kode exit untuk banyak penyebab.** Pembeda penyebab hanya ada di pesan dan log.
5. **Pemeriksaan izin dilakukan terhadap pengguna efektif.** Sebagai `root`, pemeriksaan izin hampir selalu lolos.
6. **Ukuran sumber tidak diperiksa.** Tidak ada pengecekan sisa kapasitas disk tujuan terhadap ukuran sumber.

**Saran pengembangan:** tambahkan `find "$src" ! -readable` untuk mendeteksi berkas yang tidak terbaca sejak awal, bandingkan `du -s` sumber dengan `df` tujuan, dan buat kode exit terpisah untuk "kosong" bila kelompok ingin pembeda yang lebih tajam.

---

## 7. Referensi

- Halaman manual Linux: `test(1)` / `bash(1)` (bagian *conditional expressions*), `stat(2)`, `chmod(1)`, `ls(1)`, `fork(2)`, `execve(2)`, `capabilities(7)`.
- Silberschatz, A., Galvin, P. B., & Gagne, G., *Operating System Concepts* (bab Proses, Sistem Berkas, dan Proteksi).
- Panduan Terintegrasi Project Akhir Sistem Operasi dan Praktikum Sistem Operasi, FIK UPN Veteran Jakarta (Semester Ganjil 2026/2027).
