#!/usr/bin/env bash
# Ambil discord_partner_sdk.aar dari repo PRIVATE dan letakkan di
# android/app/libs/. Dipakai oleh .github/workflows/build.yml.
#
# Variabel lingkungan yang dibutuhkan:
#   DISCORD_SDK_PRIVATE_REPO  contoh: PallSec/MyPresence-SDK
#   DISCORD_SDK_TOKEN         fine-grained PAT read-only untuk repo itu
#   DISCORD_SDK_ASSET         nama file di repo private
#                             (default: discord_partner_sdk.aar)
#
# Jika AAR > 25 MB, repo private boleh berisi file bagian:
#   discord_partner_sdk.aar.part01, .part02, ...  (digabung berurutan)
#
# Script ini TIDAK mencetak token atau Application ID.
set -euo pipefail

: "${DISCORD_SDK_PRIVATE_REPO:?DISCORD_SDK_PRIVATE_REPO belum diisi}"
: "${DISCORD_SDK_TOKEN:?DISCORD_SDK_TOKEN belum diisi}"
ASSET="${DISCORD_SDK_ASSET:-discord_partner_sdk.aar}"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "Mengambil SDK dari repo private (nama repo tidak dicetak sebagai URL token)."
# x-access-token dimasked GitHub Actions secara otomatis.
git clone --depth 1 --quiet \
  "https://x-access-token:${DISCORD_SDK_TOKEN}@github.com/${DISCORD_SDK_PRIVATE_REPO}.git" \
  "$WORK/sdk"

DEST_DIR="android/app/libs"
mkdir -p "$DEST_DIR"

if [ -f "$WORK/sdk/$ASSET" ]; then
  cp "$WORK/sdk/$ASSET" "$DEST_DIR/discord_partner_sdk.aar"
  echo "SDK ditemukan sebagai satu file: $ASSET"
else
  # Gabungkan bagian .part01, .part02, dst (urutan alami).
  shopt -s nullglob
  parts=("$WORK"/sdk/"$ASSET".part*)
  if [ "${#parts[@]}" -eq 0 ]; then
    echo "::error::File '$ASSET' (atau bagiannya) tidak ditemukan di repo private."
    echo "Isi repo private yang ditemukan:"
    ls -la "$WORK/sdk" | head -20
    exit 1
  fi
  # Urutan part: part01, part02, ..., part10 -> sort -V
  mapfile -t sorted < <(printf '%s\n' "${parts[@]}" | sort -V)
  : > "$DEST_DIR/discord_partner_sdk.aar"
  for part in "${sorted[@]}"; do
    echo "Menggabungkan $(basename "$part")"
    cat "$part" >> "$DEST_DIR/discord_partner_sdk.aar"
  done
fi

# Validasi: AAR harus ZIP valid.
if ! unzip -tq "$DEST_DIR/discord_partner_sdk.aar" >/dev/null 2>&1; then
  echo "::error::File yang diunduh bukan AAR/ZIP yang valid."
  rm -f "$DEST_DIR/discord_partner_sdk.aar"
  exit 1
fi
echo "SDK siap: $(du -h "$DEST_DIR/discord_partner_sdk.aar" | cut -f1)"
# Jangan biarkan .git repo private tertinggal di workspace.
rm -rf "$WORK/sdk/.git"
