#!/usr/bin/env bash
# Smoke test MyPresence di emulator x86_64 (GitHub Actions).
#
# Instal APK, tunggu splash hilang, ketuk tiap tab nav bar berdasarkan
# koordinat segmen (hierarki uiautomator Flutter tidak memuat teks),
# lalu tekan "Hubungkan" di Akun. GAGAL bila:
#  - screenshot tab identik dengan tab sebelumnya (tidak berpindah),
#  - crash / Flutter exception di logcat.
#
# Catatan: emulator tidak bisa menguji login Discord asli (tidak ada
# aplikasi Discord) — ini hanya membuktikan UI terbuka dan stabil.
#
# Env:
#   APK_PATH  jalur APK (default: *.apk pertama di dist/ atau apk/)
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
# Tunggu splash hilang: UI nyata jauh lebih besar (~600 KB+) daripada
# splash (~40 KB). Perubahan hash saja tidak cukup — splash juga
# berubah (jam, notifikasi). Maks 90 detik.
for i in $(seq 1 30); do
  sleep 3
  adb exec-out screencap -p > "$OUT_DIR/01-beranda.png" 2>/dev/null || true
  sz=$(stat -c%s "$OUT_DIR/01-beranda.png" 2>/dev/null || echo 0)
  echo "  polling $i: ukuran=${sz} byte"
  if [ "$sz" -gt 200000 ]; then
    echo "Splash hilang setelah $((i * 3)) detik (UI ter-render)."
    break
  fi
  if [ "$i" -eq 30 ]; then
    echo "::error::UI tidak ter-render dalam 90 detik (screenshot masih splash)."
    exit 1
  fi
done
echo "Screenshot: $OUT_DIR/01-beranda.png ($(du -h "$OUT_DIR/01-beranda.png" 2>/dev/null | cut -f1))"

# Ukuran layar & kepadatan untuk koordinat nav bar.
read -r WIDTH HEIGHT < <(adb shell wm size | awk '/Physical size:/ {print $3}' | tr 'x' ' ')
read -r DENSITY < <(adb shell wm density | awk '/Physical density:/ {print $3}')
echo "Layar: ${WIDTH}x${HEIGHT}, density=$DENSITY"
if [ -z "${WIDTH:-}" ] || [ -z "${HEIGHT:-}" ]; then
  echo "::error::Gagal membaca ukuran layar."
  exit 1
fi
# Nav bar kapsul: bottom 14dp, tinggi ~68dp → tengah di HEIGHT - 48dp.
NAV_Y=$(( HEIGHT - 48 * DENSITY / 160 ))
echo "NAV_Y=$NAV_Y"

shot() {
  local name="$1"
  adb exec-out screencap -p > "$OUT_DIR/${name}.png"
  echo "Screenshot: $OUT_DIR/${name}.png ($(du -h "$OUT_DIR/${name}.png" | cut -f1))" >&2
  md5sum "$OUT_DIR/${name}.png" | cut -d' ' -f1
}

prev_hash=$(md5sum "$OUT_DIR/01-beranda.png" | cut -d' ' -f1)
# Ketuk segmen nav bar (0=Beranda, 1=Aplikasi, 2=Pengaturan, 3=Izin, 4=Akun).
# Verifikasi lewat posisi indikator nav bar pada screenshot (latar
# gradien beranimasi membuat hash selalu berubah, jadi hash tidak
# bisa dipakai membuktikan perpindahan tab).
verify_nav() {
  # $1 = file png, $2 = indeks yang diharapkan
  python3 - "$1" "$2" "$WIDTH" "$NAV_Y" <<'PY'
import struct, sys, zlib

path, expected, width, nav_y = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
data = open(path, 'rb').read()
assert data[:8] == b'\x89PNG\r\n\x1a\n', 'bukan PNG'
pos = 8
idat = b''
w = h = None
bit_depth = color_type = None
while pos < len(data):
    length, kind = struct.unpack('>I4s', data[pos:pos + 8]); pos += 8
    chunk = data[pos:pos + length]; pos += length + 4
    if kind == b'IHDR':
        w, h, bit_depth, color_type = struct.unpack('>IIBB', chunk[:10])
        assert bit_depth == 8, f'bit depth {bit_depth} tidak didukung'
    elif kind == b'IDAT':
        idat += chunk
    elif kind == b'IEND':
        break
channels = {0: 1, 2: 3, 4: 2, 6: 4}[color_type]
raw = zlib.decompress(idat)
stride = w * channels
rows = []
prev = bytearray(stride)
off = 0
for y in range(h):
    filt = raw[off]; off += 1
    line = bytearray(raw[off:off + stride]); off += stride
    for x in range(stride):
        left = line[x - channels] if x >= channels else 0
        up = prev[x]
        ul = prev[x - channels] if x >= channels else 0
        if filt == 1:
            line[x] = (line[x] + left) & 0xFF
        elif filt == 2:
            line[x] = (line[x] + up) & 0xFF
        elif filt == 3:
            line[x] = (line[x] + (left + up) // 2) & 0xFF
        elif filt == 4:
            p = left + up - ul
            pa, pb, pc = abs(p - left), abs(p - up), abs(p - ul)
            pred = left if (pa <= pb and pa <= pc) else (up if pb <= pc else ul)
            line[x] = (line[x] + pred) & 0xFF
    rows.append(line)
    prev = line
if nav_y >= h:
    nav_y = h - 1
line = rows[nav_y]
means = []
for seg in range(5):
    x1, x2 = width * seg // 5, width * (seg + 1) // 5
    total = 0
    count = 0
    for x in range(x1, x2):
        r, g, b = line[x * channels], line[x * channels + 1], line[x * channels + 2]
        total += (r + g + b) // 3
        count += 1
    means.append(total // max(count, 1))
best = max(range(5), key=lambda i: means[i])
print(f'segmen terpilih (terang): {best} (rata-rata: {means})')
sys.exit(0 if best == expected else 1)
PY
}

# Ketuk segmen nav bar lalu polling sampai indikator menunjukkan
# segmen yang diharapkan (maks 15 detik; emulator lambat).
for spec in "1:02-aplikasi" "2:03-pengaturan" "3:04-izin" "4:05-akun" "0:06-kembali-beranda"; do
  idx="${spec%%:*}"
  name="${spec##*:}"
  x=$(( WIDTH * (2 * idx + 1) / 10 ))
  echo "Mengetuk tab $idx di ($x, $NAV_Y)..."
  adb shell input tap "$x" "$NAV_Y"
  ok=0
  for i in $(seq 1 15); do
    sleep 1
    adb exec-out screencap -p > "$OUT_DIR/${name}.png" 2>/dev/null || true
    if verify_nav "$OUT_DIR/${name}.png" "$idx"; then
      ok=1
      echo "  tab $idx terverifikasi setelah $i detik."
      break
    fi
  done
  if [ "$ok" != "1" ]; then
    echo "::error::Tab $idx tidak terverifikasi (indikator tidak pindah) — lihat $name.png."
    exit 1
  fi
done

# Akun sudah terbuka (tab terakhir di atas adalah Akun? tidak — loop
# diakhiri dengan kembali ke Beranda). Buka Akun lagi, lalu tekan
# "Hubungkan dengan Discord" di tengah layar setelah gulir ke atas.
adb shell input tap $(( WIDTH * 9 / 10 )) "$NAV_Y"
sleep 2
shot 07-akun-lagi >/dev/null
adb shell input swipe $(( WIDTH / 2 )) 300 $(( WIDTH / 2 )) 1600 300
sleep 1
# Tombol Hubungkan berada di tengah kartu Akun; ketuk posisi tengah
# layar. Bila tidak mengenai tombol, screenshot tetap berguna dan job
# tidak gagal (login asli tidak dapat diuji di emulator).
adb shell input tap $(( WIDTH / 2 )) $(( HEIGHT * 55 / 100 ))
sleep 3
shot 08-akun-hubungkan >/dev/null

adb shell am force-stop "$PKG" || true

echo "Mengumpulkan logcat..."
adb logcat -d > "$LOG_FILE"
grep -iE 'MyPresence|Flutter|FATAL|EXCEPTION|AndroidRuntime' "$LOG_FILE" > "${LOG_FILE%.txt}-filtered.txt" || true
echo "Logcat: $LOG_FILE ($(wc -l < "$LOG_FILE") baris)"

echo "Memeriksa crash / Flutter exception (hanya proses MyPresence)..."
# 'has died' dibatasi ke id.mypresence.app: proses sistem lain
# (mis. com.android.externalstorage) mati di logcat emulator adalah
# normal dan bukan kegagalan aplikasi.
if grep -E 'FATAL EXCEPTION|EXCEPTION CAUGHT|RenderBox|infinite size|Process: id\.mypresence\.app|id\.mypresence\.app.*has died' "$LOG_FILE" | head -20; then
  echo "::error::Crash atau Flutter exception ditemukan di logcat."
  exit 1
fi
echo "Tidak ada crash/Flutter exception di logcat."
