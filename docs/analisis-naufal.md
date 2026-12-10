# Materi Laporan: Bagian Pemulihan Data (Restore)

Penanggung jawab: Muhammad Naufal Ghani (2510512072), Kelompok 6, Kelas SI-PBI

## A. Analisis Konsep Sistem Operasi (untuk docs/analisis-naufal.md dan Bab 3)

**1. Sistem Berkas dan I/O**
Proses pemulihan (*restore*) bekerja dengan cara membaca arsip `.tar.gz` secara berurutan, lalu menulis ulang isinya menjadi file dan folder baru. Saat perintah `tar -xzf` dijalankan, `tar` akan memanggil `gzip` sebagai *child process* yang terhubung lewat *pipe*. Jadi, data yang terkompresi dibaca dari file, didekompresi, lalu ditulis ke disk satu per satu (proses ini bisa dilihat pakai perintah `ps --forest` saat mengekstrak arsip berukuran besar: `[tempel hasil jika kamu mengamatinya]`). Di balik layar, kernel akan menyimpan data tulisan ini di *page cache* terlebih dahulu sebelum benar-benar menyimpannya ke disk fisik. Itulah kenapa `tar` bisa terlihat selesai lebih cepat padahal proses tulis ke disk fisik sebenarnya masih berjalan.

Salah satu keputusan desain terpenting di bagian ini adalah mengekstrak file ke folder sementara (`.restore_tmp.XXXXXX`) di dalam direktori tujuan, baru kemudian memindahkannya ke nama folder final menggunakan perintah `mv`. Karena masih berada di *filesystem* yang sama, `mv` akan menjalankan operasi `rename`—sebuah operasi tunggal yang cuma mengganti entri direktori. Efeknya, dari sisi pengguna atau sistem lain, folder hasil akhir hanya punya dua kondisi: belum ada sama sekali, atau sudah ada dalam kondisi utuh (tidak pernah setengah jadi).

Folder sementara ini memang sengaja dibuat di dalam direktori tujuan supaya tetap satu *filesystem*. Kalau beda *filesystem*, `mv` bakal berubah jadi operasi *copy* lalu *delete*, sehingga sifat atomiknya hilang. Buktinya bisa dilihat pada setiap skenario penolakan (TC-R2, R3, R4, R7) yang selalu menyisakan direktori tujuan dalam keadaan kosong (`ls -A`), sementara hasil *restore* yang sukses identik 100% dengan file aslinya (`diff -r`, TC-R1). Batasannya ada pada ketiadaan perintah `fsync` di dalam skrip. Artinya, desain ini aman kalau prosesnya gagal di tengah jalan, tapi belum tentu aman kalau tiba-tiba mati lampu saat penulisan ke disk sedang berlangsung.

**2. Proteksi**
Sistem proteksinya dibagi menjadi tiga lapis:

* **Pertama:** Direktori tujuan dipastikan harus punya izin tulis (*write permission*), kalau tidak program akan keluar dengan *exit code* 3. Pengecekan ini cuma relevan kalau pengujian dijalankan pakai akun *user* biasa, karena akun `root` otomatis bisa melewati pengecekan izin file. Makanya, skenario TC-R6 akan otomatis dilewati kalau dijalankan sebagai `root`.

* **Kedua:** Isi arsip dicek dulu sebelum diekstrak. Jika ada nama file di dalam arsip yang diawali tanda `/` (*absolute path*) atau mengandung `..` (*path traversal*), prosesnya langsung ditolak (TC-R7). Sebenarnya GNU `tar` punya proteksi bawaan untuk hal ini, tapi sifatnya diam-diam. Dari percobaan saya, GNU `tar` otomatis memotong awalan `/` sehingga file masuk ke subdirektori tujuan, dan melewati file yang mengandung `..` dengan *exit code* 2 (`[ulangi di mesin kamu dan tempel hasilnya]`). Untuk kebutuhan *restore* data, menolak secara tegas dan mencatatnya di log jauh lebih aman daripada "memperbaiki" nama file secara diam-diam, karena hasil akhirnya bakal beda dengan data asli yang di-*backup*.

* **Ketiga:** Penggunaan opsi `--no-same-owner` memastikan file hasil ekstraksi dimiliki oleh akun yang menjalankan skrip *restore*, bukan mengikuti pemilik asli yang tercatat di dalam arsip. Ini sangat penting terutama kalau *restore* dijalankan pakai akun `root`.

**3. Integritas dan Pemulihan**
Proses *restore* menerapkan dua lapis pengecekan integritas, dan dua kasus uji berikut membuktikan kenapa keduanya sama-sama dibutuhkan. Pada kasus **TC-R2**, file arsip sengaja dipotong (korup), tapi *checksum* yang dipakai masih menggunakan *checksum* arsip asli. Hasilnya, `verify.sh` mendeteksi adanya ketidakcocokan (*exit code* 4) dan proses *restore* langsung menolak dengan kode 5.

Sementara itu, pada **TC-R3**, arsip juga dipotong, tapi *checksum*-nya dihitung ulang dari file yang sudah rusak tersebut. Akibatnya, gerbang pengecekan pertama lolos karena *checksum*-nya cocok. Namun, saat masuk gerbang kedua, `tar -tzf` gagal membaca aliran data `gzip` yang terputus, sehingga proses *restore* tetap menolak. Ini membuktikan bahwa *checksum* cuma menjamin file tidak berubah sejak dicatat, bukan menjamin struktur internal arsipnya sehat. Batasannya: *checksum* yang disimpan bersebelahan dengan file arsip tidak bisa melindungi data jika ada pihak yang memodifikasi keduanya sekaligus. Solusinya adalah membatasi hak akses direktori *backup* (bagian Khansa) atau menyimpan *checksum* di tempat terpisah.

**4. Manajemen Proses**
`restore.sh` berjalan sebagai satu proses utama yang memanggil `verify.sh` sebagai *child process* dan menunggunya sampai selesai. *Exit status* dari proses anak tersebut dibaca melalui `$?`, lalu dipetakan ulang: semua kegagalan verifikasi (kode 2 atau 4) maupun kegagalan membaca isi arsip akan diubah menjadi *exit code* 5. Pemanggilan `verify.sh` juga sengaja dilakukan lewat perintah `bash` agar tidak bergantung pada izin *executable* (`+x`) pada file tersebut. Selain itu, perintah `trap ... EXIT` dipasang untuk memastikan folder sementara selalu dibersihkan setiap kali skrip selesai berjalan, baik saat sukses maupun gagal. Batasannya: sinyal `SIGKILL` (`kill -9`) tidak bisa ditangkap oleh `trap`, sehingga folder sementara `.restore_tmp.*` berpotensi tertinggal jika proses dimatikan secara paksa.

**5. Sinkronisasi dan Deadlock (Analisis Jujur)**
Skrip *restore* tidak menggunakan `flock`, karena mekanisme penguncian (*locking*) di proyek ini sudah ditangani pada *pipeline backup* (bagian Rania). Jika ada dua proses *restore* yang berjalan bersamaan ke direktori tujuan yang sama, keduanya tidak akan saling bertabrakan. Pasalnya, tiap proses membuat folder sementara yang unik (`mktemp`) dan nama folder hasil akhir yang menyertakan stempel detik serta PID. Pembacaan file arsip yang sama secara bersamaan juga aman karena sifatnya *read-only*.

Ada satu hal yang bergantung pada desain komponen lain: `archive.sh` baru membuat file `.sha256` setelah proses `tar` selesai sepenuhnya. Jadi, kalau ada proses *restore* yang dijalankan saat proses *backup* masih menulis data, *restore* akan otomatis menolak karena file *checksum*-nya belum ada—semacam penanda bahwa data belum "siap". Mekanisme ini sebenarnya terjadi karena urutan eksekusi alami, bukan sinkronisasi formal. Terkait *deadlock*, kondisi ini baru terjadi kalau suatu proses menahan satu sumber daya sambil menunggu sumber daya lain. Karena *restore* tidak memegang *lock* apa pun, potensi saling tunggu (*deadlock*) tidak ada. Bagian ini murni hasil analisis, bukan fitur deteksi di dalam kode.

**6. Penjadwalan (Scheduling)**
Skrip *restore* tidak mengatur antrean atau penjadwalan prosesnya sendiri. Semuanya diserahkan sepenuhnya kepada penjadwalan bawaan kernel sistem operasi, layaknya proses-proses biasa pada umumnya. Bagian ini juga hanya berupa analisis, tidak diimplementasikan ke dalam skrip.

## B. Implementasi (untuk Bab 4)

Perintah `scripts/restore.sh <arsip.tar.gz> <dir_restore> [berkas_checksum]` bertugas memulihkan arsip ke dalam subdirektori `restore_<tanggal>_<jam>_<pid>` di dalam direktori tujuan, lalu mencetak *path* folder hasilnya ke `stdout`. Secara bawaan (*default*), file *checksum* yang dicari adalah `<arsip>.sha256`.

Alur pengecekannya berurutan seperti gerbang:

1. Mengecek kelengkapan parameter dan memastikan file arsip bisa dibaca (gagal: *exit* 2).

2. Memastikan direktori tujuan sudah ada (atau bisa dibuat) dan punya izin tulis (gagal: *exit* 3).

3. Memastikan file *checksum* tersedia dan `verify.sh` menghasilkan nilai 0 (gagal: *exit* 5).

4. Mengecek isi arsip dengan `tar -tzf` secara menyeluruh serta memastikan tidak ada *absolute path* atau `..` (gagal: *exit* 5).

5. Mengekstrak arsip ke folder sementara menggunakan opsi `--no-same-owner` (gagal: *exit* 5).

6. Memindahkan folder sementara ke nama folder final menggunakan `mv` (gagal: *exit* 1), lalu mencatatnya ke log, mencetak *path* hasil ke `stdout`, dan selesai dengan *exit* 0.

Semua pesan status dan log diarahkan ke `stderr` serta file `logs/restore.log`. Sementara itu, `stdout` dibiarkan bersih dan hanya berisi *path* folder hasil pemulihan agar mudah ditangkap dan dipakai oleh skrip lain. Untuk menjalankan dan mengujinya, cukup jalankan `./tests/make_fixtures_restore.sh` lalu diikuti `./tests/test_restore.sh`.
## Diagram Alur (Copy baris ini hingga sebelum bagian C)
flowchart TD
    Start(["Mulai: restore.sh &lt;arsip.tar.gz&gt; &lt;dir_restore&gt; [berkas_checksum]"]) --> G1

    G1{"Gerbang 1: Parameter 2-3 &amp;<br/>arsip ada serta terbaca (-f, -r)?"}
    G1 -- Tidak --> E2(["Log ERROR ke stderr &amp; logs/restore.log<br/>Exit 2 (EX_PARAM)"])
    G1 -- Ya --> G2

    G2{"Gerbang 2: mkdir -p tujuan &amp;<br/>memiliki izin tulis (-d, -w)?"}
    G2 -- Tidak --> E3(["Log ERROR ke stderr &amp; logs/restore.log<br/>Exit 3 (EX_DEST)"])
    G2 -- Ya --> G3

    G3{"Gerbang 3: Berkas .sha256 ada &amp;<br/>child process verify.sh exit 0?"}
    G3 -- Tidak --> E5_1(["Log ERROR ke stderr &amp; logs/restore.log<br/>Exit 5 (EX_CORRUPT)"])
    G3 -- Ya --> G4

    G4{"Gerbang 4: tar -tzf terbaca penuh &amp;<br/>bebas path absolut '/' atau '..'?"}
    G4 -- Tidak --> E5_2(["Log ERROR ke stderr &amp; logs/restore.log<br/>Exit 5 (EX_CORRUPT)"])
    G4 -- Ya --> T5

    T5["Tahap 5: Buat direktori sementara .restore_tmp.XXXXXX<br/>di filesystem tujuan &amp; pasang trap rm -rf EXIT"] --> EXT

    EXT{"Ekstrak: tar -xzf ... --no-same-owner<br/>(pipe gzip -&gt; page cache) berhasil?"}
    EXT -- Tidak --> TRAP1["Signal trap EXIT otomatis hapus .restore_tmp"]
    TRAP1 --> E5_3(["Log ERROR ke stderr &amp; logs/restore.log<br/>Exit 5 (EX_CORRUPT)"])
    EXT -- Ya --> T6

    T6{"Tahap 6: Direktori final belum ada &amp;<br/>mv atomik (syscall rename) berhasil?"}
    T6 -- Tidak --> TRAP2["Signal trap EXIT otomatis hapus .restore_tmp"]
    TRAP2 --> E1(["Log ERROR ke stderr &amp; logs/restore.log<br/>Exit 1 (EX_ERR)"])
    T6 -- Ya --> OK(["Lepas trap, catat INFO ke logs/restore.log<br/>Cetak path hasil ke stdout -&gt; Exit 0"])

## C. Pengujian dan Pembahasan (untuk Bab 5)

Daftar skenario pengujian yang lengkap dapat dilihat pada file `docs/kasus-uji-restore.md` (mencakup TC-R1 hingga TC-R8). Hasil pengujian terakhir menunjukkan semua 15 pemeriksaan lulus tanpa ada yang gagal (`0 failed`) pada mesin pengujian `[spesifikasi mesin kamu: misal Ubuntu 26.04 di WSL2, uutils coreutils]`, dengan bukti log tersimpan di `evidence/restore_uji.txt`. Pada skenario uji negatif, penolakan yang tepat oleh sistem dihitung sebagai keberhasilan.

Beberapa catatan perubahan selama proses pengerjaan yang perlu disampaikan secara jujur:

* Versi awal skrip *fixture* (pada PR #3) belum menyediakan variasi arsip yang rusak, sehingga bukti pengujian belum bisa direproduksi langsung dari repositori. Kekurangan ini baru dilengkapi pada PR #8.

* Skenario TC-R8 ditambahkan belakangan untuk berfungsi sebagai "alarm" otomatis jika suatu saat antarmuka (*interface*) dari skrip `archive.sh` mengalami perubahan.

* Skrip pengujian sengaja memanggil skrip lain menggunakan perintah `bash` karena beberapa file di cabang `main` tersimpan tanpa izin *executable*.

* **Pemulihan kondisi uji:** Setiap skenario tes selalu membuat direktori sementaranya sendiri dan menghapusnya otomatis lewat `trap`, sementara data *fixture* selalu dibuat ulang setiap kali pengujian dijalankan.

## D. Evaluasi dan Keterbatasan (untuk Bab 6)

Secara keseluruhan, tujuan utama komponen *restore* sudah tercapai: arsip yang valid berhasil dipulihkan secara identik, sedangkan arsip yang bermasalah langsung ditolak tanpa menyisakan file sampah atau hasil yang korup. Meski begitu, masih ada beberapa keterbatasan yang perlu dicatat:

1. Belum menggunakan `fsync`, sehingga keutuhan data di disk fisik tidak dijamin jika terjadi mati listrik mendadak saat proses tulis berlangsung.

2. Perintah `trap` tidak bisa menangkap sinyal `SIGKILL`, sehingga folder sementara masih mungkin tertinggal jika proses dimatikan secara paksa.

3. Belum ada pengecekan sisa kapasitas disk maupun batas maksimal ukuran ekstraksi, sehingga arsip yang ukurannya membengkak ekstrem berisiko memenuhi kapasitas penyimpanan.

4. *Checksum* hanya memverifikasi integritas file, bukan sebagai mekanisme autentikasi keamanan.

5. Pengujian `diff -r` hanya valid selama folder sumber tidak mengalami perubahan sejak proses *backup* dilakukan.

6. Penggunaan beban CPU dan memori saat proses *restore* berjalan belum diukur secara spesifik.

7. Skrip ini sangat bergantung pada format file `.sha256` dan struktur arsip yang dihasilkan oleh `archive.sh` (meskipun hal ini sudah dijaga oleh pengujian TC-R8).

**Saran pengembangan ke depan:** Menambahkan pengecekan ruang disk dengan `df` sebelum ekstraksi dimulai, menjumlahkan estimasi ukuran file dari output `tar -tzv` dan menolaknya jika melewati batas wajar, menambahkan perintah `sync` setelah operasi `mv`, serta menyimpan file *checksum* di lokasi terpisah yang lebih aman.

## E. Sumber dan Referensi

* Halaman manual Linux (`man pages`): `tar(1)`, `sha256sum(1)`, `mv(1)`, `rename(2)`, serta `bash(1)` (khususnya bagian `trap` dan *exit status*).

* Referensi buku teks sistem operasi sesuai RPS perkuliahan (seperti *Operating System Concepts* karya Silberschatz dkk., pada bab sistem berkas dan proteksi—silakan sesuaikan dengan daftar pustaka di RPS).
EOF
