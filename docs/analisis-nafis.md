# Analisis Konsep Sistem Operasi & Implementasi: Pembuatan Arsip Backup

**Penanggung jawab:** Ahmad Nafis Ridho (2510512048)  
**Peran:** Anggota 2 — Pembuatan Arsip `.tar.gz` dan Pengamatan Proses, CPU, & Memori  
**Kelompok:** Kelompok 6 | Kelas SI-PBI | Proyek 5A (*Sistem Otomasi Backup dan Pemulihan Data Linux*)

---

## 1. Ringkasan Implementasi (`scripts/archive.sh`)

Skrip `scripts/archive.sh` bertugas mengarsipkan direktori sumber menjadi berkas terkompresi `.tar.gz` bertimestamp (`backup_YYYYMMDD_HHMMSS.tar.gz`) beserta berkas checksum SHA-256 (`<nama_arsip>.sha256`).

- **Pemakaian:** `./scripts/archive.sh <direktori_sumber> <direktori_tujuan>`
- **Kontrak keluaran:**
  - `stdout`: hanya mencetak path lengkap arsip final (`$ARSIP`) satu baris saat sukses, sehingga mudah ditangkap oleh `scripts/backup.sh` maupun skrip pengujian integrasi (`tests/test_restore.sh`).
  - `stderr` dan file log (`LOG`, default `logs/backup.log`): seluruh pesan status `OK` / `GAGAL`.
- **Kode exit status:**
  - `0`: arsip dan berkas `.sha256` berhasil dibuat.
  - `1`: parameter tidak lengkap/kosong, nama arsip sudah ada (menolak penimpaan), atau kegagalan pada tahap `tar`, `mv`, atau `sha256sum`.
  - `2`: direktori sumber tidak tersedia, tidak dapat dibaca/ditelusuri (`-r`, `-x`), atau bernilai `/`.
  - `3`: direktori tujuan tidak tersedia, tidak dapat ditulis/ditelusuri (`-w`, `-x`), atau sama dengan / berada di dalam direktori sumber.

### Alur Kerja `scripts/archive.sh`

```mermaid
flowchart TD
    Start(["Mulai: archive.sh <sumber> <tujuan>"]) --> P1
    P1{"Parameter = 2 & tidak kosong?"}
    P1 -- Tidak --> E1(["Pesan pemakaian ke stderr -> Exit 1"])
    P1 -- Ya --> P2

    P2{"Sumber valid (-d, -r, -x) & bukan /?"}
    P2 -- Tidak --> E2(["Log GAGAL -> Exit 2"])
    P2 -- Ya --> P3

    P3{"Tujuan valid (-d, -w, -x) & tidak di dalam sumber?"}
    P3 -- Tidak --> E3(["Log GAGAL -> Exit 3"])
    P3 -- Ya --> P4

    P4{"Arsip / .partial / .sha256 dengan nama sama sudah ada?"}
    P4 -- Ya --> E1b(["Log GAGAL (tolak timpa) -> Exit 1"])
    P4 -- Tidak --> P5

    P5["Pasang trap cleanup EXIT\nJalankan tar -czf <arsip>.partial -C <parent> -- <base>"] --> P6
    P6{"tar & mv -n .partial -> .tar.gz berhasil?"}
    P6 -- Tidak --> T1["trap hapus .partial -> Exit 1"]
    P6 -- Ya --> P7

    P7["cd tujuan & sha256sum -> .sha256.partial\nmv -f .sha256.partial -> .sha256"] --> P8
    P8{"Checksum berhasil?"}
    P8 -- Tidak --> T2["Hapus .tar.gz & trap hapus .partial -> Exit 1"]
    P8 -- Ya --> OK(["Lepas trap, log OK ke stderr/log\nCetak path arsip ke stdout -> Exit 0"])
```

---

## 2. Analisis Konsep Sistem Operasi

### 2.1 Manajemen Proses dan IPC (Pipa `tar` → `gzip`)

Saat `scripts/archive.sh` dijalankan, proses induk (`bash`) mengeksekusi perintah `tar -czf`. Karena opsi `-z` aktif, `tar` tidak melakukan kompresi sendiri di dalam satu proses tunggal, melainkan membuat proses anak (*child process*) `gzip` (melalui `/bin/sh -c gzip`) dan menghubungkan keduanya menggunakan **pipa (*anonymous pipe*)**.

Pada pengamatan nyata terhadap beban 300 MB (`evidence/uji_beban_nafis.txt`), hubungan induk-anak dan pembagian kerja antarproses terlihat langsung melalui `ps -ef --forest`:

```text
PID 955 (PPID 838, CPU  0%) : bash ./scripts/archive.sh /tmp/uji_beban_nafis/beban_300mb ...
 └─ PID 962 (PPID 955, CPU  4%) : tar -czf .../backup_20261211_134823.tar.gz.partial -C ... -- beban_300mb
     └─ PID 963 (PPID 962, CPU  0%) : /bin/sh -c gzip
         └─ PID 964 (PPID 963, CPU 99%) : gzip
```

- `tar` membaca berkas sumber secara berurutan dan mengalirkan blok data mentah ke pipa (`4%` CPU).
- `gzip` membaca aliran tersebut dari pipa, melakukan kompresi, lalu menulis hasil terkompresi ke berkas `.partial` (`99%` CPU).
- `bash` menunggu `tar` selesai, membaca *exit status* proses anak, lalu menjalankan `sha256sum` dalam *subshell* terpisah.
- Skrip memasang `trap cleanup EXIT` untuk membersihkan berkas `.partial` dan `.sha256.partial` apabila skrip berhenti karena error atau sinyal terminasi normal. Keterbatasannya, `SIGKILL` (`kill -9`) tidak dapat ditangkap oleh `trap`.

### 2.2 Sistem Berkas dan I/O

Keputusan rancangan pada sisi sistem berkas dan I/O mencakup empat hal utama:

1. **Penulisan sementara `.partial` + publikasi atomik (`mv -n`):** `tar` menulis seluruh aliran kompresi ke `<arsip>.partial` di dalam direktori tujuan yang sama. Baru setelah `tar` keluar dengan status `0`, berkas dipindahkan ke nama final `.tar.gz` menggunakan `mv`. Karena sumber dan tujuan `mv` berada pada *filesystem* yang sama, operasi yang terjadi adalah *syscall* `rename` yang atomik (mengganti entri direktori tanpa menyalin ulang data). Hal yang sama diterapkan pada berkas `.sha256` melalui `.sha256.partial`. Dengan demikian, komponen lain (seperti `verify.sh` atau `restore.sh`) tidak akan menjumpai berkas `.tar.gz` atau `.sha256` yang setengah tertulis.
2. **Penyimpanan path relatif (`-C`):** `tar` dijalankan dengan `-C "$(dirname -- "$SUMBER_ABS")" -- "$(basename -- "$SUMBER_ABS")"`. Hasil `tar -tzf` pada `TC-A1` membuktikan seluruh isi arsip tersimpan relatif (`dokumen_uji/a.txt`, `dokumen_uji/laporan bulanan.txt`, `dokumen_uji/sub/catatan.txt`) tanpa awalan `/`. Ini juga memastikan kompatibilitas dengan `scripts/restore.sh` yang menolak arsip ber-path absolut.
3. **Format berkas `.sha256` portabel:** pembuatan checksum dilakukan setelah `cd` ke direktori tujuan agar baris checksum hanya memuat nama berkas (`<hash>  backup_YYYYMMDD_HHMMSS.tar.gz`), sehingga tetap valid saat arsip dipindahkan atau diverifikasi di direktori lain.
4. **Streaming I/O:** `tar`, `gzip`, dan `sha256sum` memproses data per blok melalui buffer kecil, bukan memuat seluruh ukuran direktori sumber ke memori sekaligus.

### 2.3 Pengamatan Penggunaan CPU dan Memori (2 Ukuran Beban)

#### Kondisi Awal Lingkungan Pengujian
Pengukuran dilakukan pada **11 Desember 2026** di WSL2 Ubuntu 26.04 LTS dengan **Docker Desktop ditutup** agar kapasitas memori tidak terbagi:
- **Kernel & arsitektur:** `Linux 6.6.114.1-microsoft-standard-WSL2 x86_64`
- **CPU:** `16` vCPU (`nproc`)
- **Memori awal (`free -h`):** Total `11 GiB`, terpakai `930 MiB`, tersedia `10 GiB`; Swap `3,0 GiB` (`0 B` terpakai)
- **Direktori uji (`/tmp`):** ter-mount sebagai `tmpfs` (`5,8 GB`, terpakai `310 MB` / `6%`)
- **Data beban dummy:** file byte acak dari `/dev/urandom` agar `gzip` benar-benar mengolah seluruh byte:
  - Beban kecil: `10 MB` (`/tmp/uji_beban_nafis/beban_10mb`)
  - Beban besar: `300 MB` (`/tmp/uji_beban_nafis/beban_300mb`, 30× beban kecil)
- **Alat ukur:** `/usr/bin/time -v` (GNU `time`, path lengkap), masing-masing dijalankan 3 kali dengan jeda `sleep 1` antar-run. Bukti keluaran lengkap tersimpan di `evidence/uji_beban_nafis.txt`.

#### Tabel Hasil Pengukuran (`/usr/bin/time -v`)

| Beban | Run | Elapsed (s) | User (s) | System (s) | CPU (%) | Max RSS (KB) | Major PF | Minor PF | Vol. CS | FS Inputs | Exit |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **10 MB** | 1 | 0,60 | 0,44 | 0,13 | 94% | 8320 | 15 | 5664 | 425 | 1488 | 0 |
| **10 MB** | 2 | 0,54 | 0,43 | 0,08 | 97% | 8320 | 0 | 5669 | 416 | 0 | 0 |
| **10 MB** | 3 | 0,56 | 0,42 | 0,12 | 96% | 8576 | 0 | 5670 | 415 | 0 | 0 |
| **Rata-rata 10 MB** | — | **0,57** | **0,43** | **0,11** | **95,7%** | **8405** | — | **5668** | **419** | — | — |
| **300 MB** | 1 | 13,83 | 12,53 | 1,84 | 103% | 8320 | 0 | 5667 | 9696 | 0 | 0 |
| **300 MB** | 2 | 13,94 | 12,62 | 1,81 | 103% | 8320 | 0 | 5659 | 9693 | 0 | 0 |
| **300 MB** | 3 | 12,63 | 11,37 | 1,73 | 103% | 8576 | 0 | 5677 | 9690 | 0 | 0 |
| **Rata-rata 300 MB** | — | **13,47** | **12,17** | **1,79** | **103%** | **8405** | — | **5668** | **9693** | — | — |

*(Catatan: `Swaps = 0` dan `File system outputs = 0` di seluruh run.)*

#### Pembahasan Hasil CPU dan Memori
1. **CPU > 100% (`103%`) pada beban 300 MB:** nilai di atas 100% menunjukkan eksekusi **paralel di lebih dari satu core CPU** oleh pipa `tar` dan `gzip`. Ini cocok langsung dengan pengamatan `ps -ef --forest` di mana `gzip` memakai ~`99%` satu core dan `tar` memakai ~`4%` core lain. Waktu komputasi didominasi oleh *User time* (`11,37–12,62 s` vs *System time* `1,73–1,84 s`), menandakan proses pengarsipan `.tar.gz` untuk data acak bersifat **CPU-bound** pada tahap kompresi `gzip` (dan sebagian hashing `sha256sum`).
2. **Penggunaan memori (Max RSS) konstan meski beban naik 30×:** nilai *Maximum resident set size* pada 10 MB dan 300 MB sama-sama berada pada kisaran **`8320–8576 KB` (~8,1–8,4 MiB)** tanpa terjadi *swapping* (`Swaps: 0`). Ini membuktikan arsitektur pipa bekerja secara *streaming* sehingga tidak memerlukan RAM sebanding dengan ukuran arsip.
3. **Run pertama 10 MB lebih lambat karena *page cache* dan pemuatan awal:** pada 10 MB Run 1 (`0,60 s`), tercatat `15` *Major page faults* dan `1488` *File system inputs* karena biner dan pustaka (`tar`, `gzip`, `sha256sum`) pertama kali dimuat dari penyimpanan ke memori. Pada Run 2 (`0,54 s`) dan Run 3 (`0,56 s`), *Major page faults* dan *File system inputs* turun menjadi **`0`** karena halaman biner sudah tersimpan di *page cache* kernel.
4. **Kenaikan *Voluntary Context Switches*:** perpindahan konteks sukarela melonjak dari rata-rata `419` (10 MB) menjadi `9693` (300 MB, sekitar 23×). Hal ini wajar karena aliran data 30× lebih besar memicu jauh lebih banyak operasi *read*/*write* pada pipa antarproses yang membuat proses menunggu giliran saat buffer pipa penuh atau kosong.
5. **Pengaruh `tmpfs` pada `/tmp` (catatan jujur):** karena `/tmp` pada lingkungan WSL2 ini ter-mount sebagai `tmpfs` (sistem berkas berbasis RAM), seluruh baca/tulis data uji terjadi di memori sehingga `File system outputs` tercatat `0`. Artinya, pengukuran ini menggambarkan beban CPU kompresi, IPC pipa, dan konsumsi RAM proses secara jernih, tetapi belum merepresentasikan latensi I/O disk fisik (SSD/HDD).

### 2.4 Proteksi

Proteksi pada `scripts/archive.sh` diterapkan melalui pemeriksaan izin Linux dan batas direktori sebelum proses pengarsipan dimulai:
- **Sumber (`exit 2`):** wajib berupa direktori yang memiliki izin baca (`-r`) dan telusur (`-x`), serta menolak direktori root (`/`).
- **Tujuan (`exit 3`):** wajib berupa direktori yang sudah ada dan memiliki izin tulis (`-w`) serta telusur (`-x`). Pada `TC-A2`, direktori tujuan diubah menjadi *read-only* (`chmod a-w`) dan diuji menggunakan akun biasa (`nafisr`), bukan `root`, sehingga skrip menolak dengan `exit 3` dan direktori tujuan tetap bersih. (Jika dijalankan sebagai `root`, kernel melewati pemeriksaan izin tulis sehingga skenario read-only otomatis dilewati oleh skrip uji.)
- **Pencegahan arsip rekursif (`exit 3`):** path absolut hasil `pwd -P` dibandingkan agar direktori tujuan tidak sama dengan atau berada di dalam direktori sumber (`TC-A5`).
- **Pencegahan penimpaan (`exit 1`):** menolak pembuatan arsip baru bila berkas `.tar.gz`, `.partial`, atau `.sha256` dengan nama timestamp yang sama sudah ada.

### 2.5 Sinkronisasi, Deadlock, dan Penjadwalan (Analisis Jujur)

- **Sinkronisasi:** `scripts/archive.sh` tidak menerapkan `flock` secara internal karena penguncian kritis (*critical section*) untuk keseluruhan pipeline backup dikelola oleh `scripts/backup.sh` (bagian Rania). Pengecekan keberadaan berkas dan `mv -n` di `archive.sh` hanya berfungsi sebagai pengaman tambahan terhadap penimpaan berkas, bukan pengganti lock konkurensi.
- **Deadlock:** karena `archive.sh` tidak memegang *lock* apa pun, tidak terdapat kondisi *hold and wait* maupun *circular wait* dari skrip ini. Ini merupakan analisis konseptual, bukan fitur deteksi deadlock.
- **Penjadwalan:** urutan eksekusi proses `bash`, `tar`, `gzip`, dan `sha256sum` sepenuhnya diserahkan kepada *CPU scheduler* kernel Linux; tidak ada mekanisme antrean atau perubahan prioritas penjadwalan di dalam skrip.

---

## 3. Pengujian dan Pembahasan

Seluruh skenario fungsional dijalankan otomatis melalui `./tests/uji_archive.sh` pada lingkungan WSL2 Ubuntu 26.04 LTS dengan akun non-root (`nafisr`). Bukti keluaran nyata tersimpan di `evidence/archive_uji.txt` (`11 lulus, 0 gagal, 0 dilewati`).

| ID | Jenis | Skenario & Prasyarat | Hasil Diharapkan | Hasil Aktual | Exit | Bukti |
|---|---|---|---|---|---:|---|
| **TC-A1** | Positif | Sumber berisi file biasa, file berspasi (`laporan bulanan.txt`), dan subfolder (`sub/catatan.txt`); tujuan dapat ditulis. | Arsip `.tar.gz` & `.sha256` terbentuk, tidak ada `.partial`, isi `tar -tzf` sesuai & path relatif, `sha256sum -c` OK. | Lulus penuh (`dokumen_uji/...` lengkap, `sha256sum -c`: `OK`). | `0` | `evidence/archive_uji.txt` |
| **TC-A2** | Negatif (Utama) | Direktori tujuan ada tetapi dibuat *read-only* (`chmod a-w`); dijalankan akun non-root. | Ditolak sebelum `tar`, tujuan tetap kosong (`ls -A`). | Pesan `GAGAL: tujuan tidak tersedia atau tidak dapat ditulis`, direktori tetap bersih. | `3` | `evidence/archive_uji.txt` |
| **TC-A3** | Negatif | Direktori tujuan tidak tersedia (`/tmp/.../tujuan_tidak_ada`). | Ditolak sebelum `tar`. | Pesan `GAGAL: tujuan tidak tersedia atau tidak dapat ditulis`. | `3` | `evidence/archive_uji.txt` |
| **TC-A4** | Negatif | Direktori sumber tidak tersedia (`/tmp/.../sumber_tidak_ada`). | Ditolak sebelum `tar`. | Pesan `GAGAL: sumber tidak tersedia atau tidak dapat dibaca`. | `2` | `evidence/archive_uji.txt` |
| **TC-A5** | Negatif | Direktori tujuan berada di dalam sumber (`dokumen_uji/sub`). | Ditolak sebelum `tar`, tidak ada arsip rekursif terbentuk. | Pesan `GAGAL: direktori tujuan tidak boleh sama dengan atau berada di dalam sumber`, tujuan bersih. | `3` | `evidence/archive_uji.txt` |
| **TC-A6** | Negatif | Skrip dipanggil hanya dengan 1 parameter. | Pesan cara pemakaian ke `stderr`, proses berhenti. | Pesan `Pemakaian: ...` tampil di `stderr`. | `1` | `evidence/archive_uji.txt` |
| **TC-B1 / B2** | Beban | Pengukuran 2 beban dummy (`10 MB` & `300 MB` acak, masing-masing 3× run dengan `/usr/bin/time -v`) + `ps -ef --forest`. | Seluruh run sukses (`exit 0`), metrik CPU/memori & pipa `tar`→`gzip` tercatat. | Semua 6 run `exit 0`; CPU 94–97% (10 MB) vs 103% (300 MB), Max RSS ~8,3–8,6 MB, proses `tar`+`gzip` teramati. | `0` | `evidence/uji_beban_nafis.txt` |

**Pemulihan kondisi uji:** `tests/uji_archive.sh` membuat seluruh data dummy dan log uji di direktori sementara `mktemp -d` serta memasang `trap` yang mengembalikan izin tulis (`chmod -R u+w`) lalu menghapus direktori tersebut secara otomatis (`rm -rf`) saat selesai. Untuk uji beban, seluruh berkas dummy di `/tmp/uji_beban_nafis` dihapus dengan `rm -rf /tmp/uji_beban_nafis` segera setelah pencatatan selesai.

---

## 4. Evaluasi dan Keterbatasan

Tujuan komponen pembuatan arsip dan pengamatan beban telah tercapai: arsip terbentuk dengan struktur path relatif, integritas checksum terjaga, seluruh skenario negatif ditolak dengan kode exit tepat tanpa meninggalkan berkas sisa, dan perilaku CPU/memori serta pipa proses berhasil diamati pada dua ukuran beban.

Beberapa keterbatasan yang secara jujur masih ada pada implementasi saat ini:
1. **Belum memeriksa sisa kapasitas disk (`df`)** sebelum `tar` dijalankan, sehingga arsip berukuran sangat besar tetap berisiko gagal di tengah jalan apabila ruang penyimpanan habis (walau berkas `.partial` tetap akan dibersihkan oleh `trap`).
2. **Belum memanggil `fsync`/`sync`** setelah `mv`, sehingga keutuhan data ke disk fisik belum dijamin apabila terjadi mati listrik mendadak saat data masih di *page cache*.
3. **Tidak kebal terhadap `SIGKILL` (`kill -9`):** jika proses dimatikan paksa, `trap cleanup EXIT` tidak dieksekusi sehingga berkas `.partial` dapat tertinggal di direktori tujuan.
4. **Granularitas timestamp per detik (`%Y%m%d_%H%M%S`):** dua pemanggilan `archive.sh` pada detik yang sama ke direktori tujuan yang sama akan ditolak pada pemanggilan kedua karena proteksi penimpaan.
5. **Uji beban pada `/tmp` (`tmpfs`):** tidak mengukur latensi baca/tulis disk fisik; untuk pengamatan disk I/O murni di masa depan, pengujian dapat diulang pada direktori berbasis *ext4* disk disertai pengosongan cache (`drop_caches`) bila diizinkan.

---

## 5. Referensi

- Halaman manual Linux (`man pages`): `tar(1)`, `gzip(1)`, `sha256sum(1)`, `mv(1)`, `rename(2)`, `time(1)`, `ps(1)`, dan `bash(1)`.
- Silberschatz, A., Galvin, P. B., & Gagne, G., *Operating System Concepts* (bab Manajemen Proses, IPC/Pipe, Memori Virtual & *Page Fault*, serta Sistem Berkas & Proteksi).
- Panduan Terintegrasi Project Akhir Sistem Operasi dan Praktikum Sistem Operasi, FIK UPN Veteran Jakarta (Semester Ganjil 2026/2027).
