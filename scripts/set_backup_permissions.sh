#!/usr/bin/env bash

# Script untuk mengatur hak akses direktori backup

CONFIG="config/backup-permissions.conf"

# Memastikan file konfigurasi tersedia
if [ ! -f "$CONFIG" ]; then
    echo "ERROR: File konfigurasi tidak ditemukan."
    exit 1
fi

# Membaca konfigurasi
source "$CONFIG"

# Memastikan script dijalankan sebagai root
if [ "$EUID" -ne 0 ]; then
    echo "ERROR: Jalankan script menggunakan sudo."
    exit 1
fi

# Membatasi lokasi pengujian
if [ "$BACKUP_DIR" != "/tmp/backup-access-demo" ]; then
    echo "ERROR: Direktori tidak sesuai dengan lokasi pengujian."
    exit 2
fi

# Memastikan direktori tersedia
if [ ! -d "$BACKUP_DIR" ]; then
    echo "ERROR: Direktori backup tidak ditemukan."
    exit 2
fi

# Memastikan user dan group tersedia
if ! id "$BACKUP_USER" >/dev/null 2>&1; then
    echo "ERROR: User tidak ditemukan."
    exit 3
fi

if ! getent group "$BACKUP_GROUP" >/dev/null 2>&1; then
    echo "ERROR: Group tidak ditemukan."
    exit 3
fi

# Mengatur kepemilikan direktori
if ! chown "$BACKUP_USER:$BACKUP_GROUP" "$BACKUP_DIR"; then
    echo "ERROR: Gagal mengatur kepemilikan direktori."
    exit 4
fi

# Mengatur permission direktori
if ! chmod "$DIR_PERMISSION" "$BACKUP_DIR"; then
    echo "ERROR: Gagal mengatur permission direktori."
    exit 4
fi

# Mengatur kepemilikan dan permission file langsung di dalam direktori
if ! find "$BACKUP_DIR" -mindepth 1 -maxdepth 1 -type f \
    -exec chown "$BACKUP_USER:$BACKUP_GROUP" {} \; \
    -exec chmod "$FILE_PERMISSION" {} \;
then
    echo "ERROR: Gagal mengatur permission file."
    exit 4
fi

echo "Backup permissions berhasil diterapkan."
exit 0
