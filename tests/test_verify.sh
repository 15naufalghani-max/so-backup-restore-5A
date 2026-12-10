#!/usr/bin/env bash

cd "$(dirname "$0")/.." || exit 1

S="scripts/verify.sh"
T=$(mktemp -d) || exit 1

trap 'rm -rf "$T"' EXIT

ARSIP="$T/arsip-positif.tar.gz"
CHECKSUM="$T/arsip-positif.tar.gz.sha256"

# PENGUJIAN POSITIF
echo "arsip untuk pengujian" > "$ARSIP"
sha256sum "$ARSIP" > "$CHECKSUM"

"$S" "$ARSIP"
STATUS=$?

if [ "$STATUS" -ne 0 ]; then
    echo "PENGUJIAN POSITIF: GAGAL (exit $STATUS)"
    exit 1
fi

echo "PENGUJIAN POSITIF: LULUS (exit $STATUS)"

# PENGUJIAN NEGATIF
echo "arsip sudah diubah" > "$ARSIP"

"$S" "$ARSIP"
STATUS=$?

if [ "$STATUS" -ne 4 ]; then
    echo "PENGUJIAN NEGATIF: GAGAL (exit $STATUS)"
    exit 1
fi

echo "PENGUJIAN NEGATIF: LULUS (exit $STATUS)"

echo "SEMUA PENGUJIAN BERHASIL"
exit 0
