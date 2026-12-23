#!/usr/bin/env bash
# Smoke test MyPresence di emulator x86_64 (GitHub Actions).
#
# Instal APK, buka semua tab, tekan "Hubungkan" di Akun, lalu simpan
# screenshot + logcat. GAGAL bila ada crash atau Flutter exception.
# Token tidak pernah dicetak: log native hanya mencatat
# keberhasilan/gagal operasi auth.
#
# Env:
#   APK_PATH  jalur APK (default: *.apk pertama di dist/)
#   OUT_DIR   folder screenshot (default: screenshots)
#   LOG_FILE  file logcat penuh (default: emulator-logcat.txt)
set -euo pipefail

# Setiap step Actions adalah shell baru: PATH tidak diwariskan dari
# step sebelumnya, jadi platform-tools dimasukkan di sini.
export PATH="${ANDROID_HOME:-/usr/local/lib/android/sdk}/platform-tools:$PATH"

PKG="id.mypresence.app"
MAIN="${PKG}/.MainActivity"
OUT_DIR="${OUT_DIR:-screenshots}"
LOG_FILE="${LOG_FILE:-emulator-logcat.txt}"

# '|| true': ls mengembalikan 2 bila salah satu pola tak cocok; tanpa
# ini set -e + pipefail membunuh skrip sebelum pemeriksaan APK.
APK_PATH="${APK_PATH:-$(ls dist/*.apk apk/*.apk 2>/dev/null | head -1 || true)}"
if [ -z "${APK_PATH:-}" ] || [ ! -f "$APK_PATH" ]; then
  echo "::error::APK tidak ditemukan (APK_PATH='${APK_PATH:-<kosong>}', dist/ kosong?)"
  exit 1
fi
mkdir -p "$OUT_DIR"
echo "APK: $APK_PATH"
echo "OUT_DIR: $OUT_DIR"

# Kumpulkan logcat + screenshot kegagalan apa pun jalurnya, karena
# setelah emulator berhenti adb tidak lagi tersedia untuk job lanjutan.
collect_on_exit() {
  local rc=$?
  adb logcat -d > "$LOG_FILE" 2>/dev/null || true
  grep -iE 'MyPresence|Flutter|FATAL|EXCEPTION|AndroidRuntime' "$LOG_FILE" > "${LOG_FILE%.txt}-filtered.txt" 2>/dev/null || true
  adb exec-out screencap -p > "$OUT_DIR/99-final.png" 2>/dev/null || true
  echo "collect_on_exit: rc=$rc, logcat=$LOG_FILE, screenshots: $(ls "$OUT_DIR" 2>/dev/null | tr '\n' ' ')"
}
trap collect_on_exit EXIT

adb version
adb devices -l
adb wait-for-device
echo "sys.boot_completed=$(adb shell getprop sys.boot_completed)"
adb shell getprop sys.boot_completed | grep -q '^1$' || {
  echo "Emulator belum boot selesai."; exit 1; }

echo "Menginstal APK..."
adb install -r -g "$APK_PATH"
adb shell pm list packages | grep mypresence || echo "::warning::Paket tidak terlihat setelah instal."
adb logcat -c

echo "Menjalankan aplikasi..."
adb shell am start -n "$MAIN"
sleep 5
adb shell dumpsys activity activities 2>/dev/null | grep -m1 'mResumedActivity\|topResumedActivity' || true

shot() {
  local name="$1"
  adb exec-out screencap -p > "$OUT_DIR/${name}.png"
  echo "Screenshot: $OUT_DIR/${name}.png ($(du -h "$OUT_DIR/${name}.png" | cut -f1))"
}

# Temukan node teks di hierarki UI dan ketuk tengah bounds-nya.
# Mengembalikan 1 bila teks tidak ditemukan.
tap_text() {
  local wanted="$1"
  adb shell uiautomator dump /sdcard/window_dump.xml >/dev/null 2>&1 || true
  adb shell cat /sdcard/window_dump.xml > /tmp/window_dump.xml || {
    echo "Gagal dump hierarki UI untuk '${wanted}'."; return 1; }
  local coords
  coords="$(python3 - "$wanted" <<'PY'
import re, sys, xml.etree.ElementTree as ET
wanted = sys.argv[1]
tree = ET.parse('/tmp/window_dump.xml')
for node in tree.iter('node'):
    text = node.get('text', '')
    if text == wanted or wanted in text:
        m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', node.get('bounds', ''))
        if m:
            x1, y1, x2, y2 = map(int, m.groups())
            print(f"{(x1 + x2) // 2} {(y1 + y2) // 2}")
            break
PY
)"
  if [ -z "$coords" ]; then
    echo "Teks '${wanted}' tidak ditemukan di layar."
    return 1
  fi
  echo "Mengetuk '${wanted}' di $coords"
  adb shell input tap $coords
}

shot 01-beranda
# Saat menyusut, label nav hilang; hierarki tetap berisi node teksnya
# bila tidak menyusut. Ketuk ikon via teks label; bila gagal, coba lagi
# setelah gulir ke atas (tap area atas layar).
for pair in "Aplikasi:02-aplikasi" "Pengaturan:03-pengaturan" "Izin:04-izin" "Akun:05-akun"; do
  label="${pair%%:*}"
  name="${pair##*:}"
  tap_text "$label" || {
    echo "Label nav '${label}' tak terlihat (nav menyusut?) — gulir ke atas lalu coba lagi."
    adb shell input swipe 540 900 540 300 300
    sleep 1
    tap_text "$label" || echo "::warning::Tidak bisa membuka tab ${label}."
  }
  sleep 2
  shot "$name"
done

echo "Menekan Hubungkan di tab Akun..."
if tap_text "Hubungkan dengan Discord"; then
  sleep 3
  shot 06-akun-hubungkan
else
  echo "::warning::Tombol 'Hubungkan dengan Discord' tidak ditemukan."
  shot 06-akun-hubungkan
fi

adb shell am force-stop "$PKG" || true

echo "Mengumpulkan logcat..."
adb logcat -d > "$LOG_FILE"
grep -iE 'MyPresence|Flutter|FATAL|EXCEPTION|AndroidRuntime' "$LOG_FILE" > "${LOG_FILE%.txt}-filtered.txt" || true
echo "Logcat: $LOG_FILE ($(wc -l < "$LOG_FILE") baris)"

echo "Memeriksa crash / Flutter exception..."
if grep -E 'FATAL EXCEPTION|EXCEPTION CAUGHT|RenderBox|infinite size|has died' "$LOG_FILE" | head -20; then
  echo "::error::Crash atau Flutter exception ditemukan di logcat."
  exit 1
fi
echo "Tidak ada crash/Flutter exception di logcat."
