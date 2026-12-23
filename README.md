# MyPresence

Aplikasi Android yang menampilkan aplikasi yang sedang kamu buka sebagai
**Discord Rich Presence** — login Discord OAuth2 PKCE resmi, tanpa kata
sandi atau token akun yang diminta.

- Flutter (Dart) + Kotlin + JNI/C++
- Discord Social SDK resmi **1.11.25943** (Android)
- Minimal Android 7.0 (API 24)
- Foreground service native: status tetap muncul saat diminimize,
  berganti saat pindah aplikasi, dan hilang saat kembali ke layar utama
- Bahasa Indonesia, tema gelap ala Discord
- APK di-build lewat **GitHub Actions** (tidak perlu komputer)

> **Penting:** APK yang di-build tanpa SDK adalah **build preview** —
> UI dan deteksi aplikasi jalan, tetapi tidak ada yang dikirim ke
> Discord. Untuk build full, gunakan mode `full` (SDK diunduh dari
> release tag `sdk`).

---

## Daftar isi

1. [Daftar isi](#daftar-isi)
2. [Bagian 1 — Build pertama (preview, 5 menit, dari HP)](#bagian-1--build-pertama-preview-5-menit-dari-hp)
3. [Bagian 2 — Application ID, redirect, dan SDK resmi](#bagian-2--application-id-redirect-dan-sdk-resmi)
4. [Bagian 3 — Build FULL dan instal APK](#bagian-3--build-full-dan-instal-apk)
5. [Bagian 4 — Pakai aplikasi di HP](#bagian-4--pakai-aplikasi-di-hp)
6. [Bagian 5 — Peta tahap & status pengujian](#bagian-5--peta-tahap--status-pengujian)
7. [Fitur](#fitur)
8. [Arsitektur teknis](#arsitektur-teknis)
9. [Menjalankan di komputer (opsional)](#menjalankan-di-komputer-opsional)
10. [Masalah umum](#masalah-umum)

---

## Bagian 1 — Build pertama (preview, 5 menit, dari HP)

1. Buka repo ini di browser HP → tab **Actions**.
2. Pilih workflow **Build APK** → **Run workflow**.
3. Mode biarkan **preview** → **Run workflow**.
4. Tunggu sampai hijau (sekitar 5–15 menit pertama kali).
5. Di halaman run, buka **Artifacts** → unduh `mypresence-apk-preview`.
6. Ekstrak ZIP, salin `MyPresence-preview-xxxxxxx.apk` ke HP,
   lalu ketuk untuk memasang (izinkan instal dari sumber tidak dikenal
   bila diminta).

Build preview berguna untuk memeriksa UI, daftar aplikasi, dan
deteksi foreground. Status di Beranda akan menampilkan
**"PREVIEW — tanpa SDK"** secara jujur.

---

## Bagian 2 — Application ID, redirect, dan SDK resmi

Data proyek sudah ditetapkan:

- **Application ID**: `1585171308965134538` — dibaca dari GitHub
  Secret `DISCORD_APP_ID`, tidak ditulis di kode.
- **Redirect OAuth2**: `discord-1585171308965134538:/authorize/callback`
  — sudah didaftarkan di Developer Portal.
- **SDK**: `DiscordSocialSdk-1.11.25943.zip` di GitHub Release repo ini,
  tag **`sdk`**.

Satu-satunya hal yang perlu kamu siapkan di Portal:

1. Buka https://discord.com/developers/applications → aplikasi
   `MyPresence` (ID di atas).
2. Aktifkan **Discord Social SDK** (Getting Started) bila belum.
3. Tab **OAuth2**: aktifkan **Public Client** (wajib untuk login
   PKCE tanpa server sendiri) dan pastikan redirect di atas ada.
   Simpan perubahan.

> Aplikasi ini **tidak pernah** meminta kata sandi, token akun,
> client secret, atau token bot. Login memakai OAuth2 PKCE resmi
> (scope `GetDefaultPresenceScopes`) dan token disimpan di Keystore
> perangkat.

### Secret yang dibutuhkan

Di repo **MyPresence** → **Settings → Secrets and variables →
Actions → Secrets**:

| Secret | Isi |
|--------|-----|
| `DISCORD_APP_ID` | `1585171308965134538` (angka di atas) |
| `KEYSTORE_BASE64` | Keystore dikodekan base64 (opsional, lihat Bagian Signing) |
| `KEYSTORE_PASSWORD` | Kata sandi keystore (opsional) |
| `KEY_ALIAS` | Alias key (opsional) |
| `KEY_PASSWORD` | Kata sandi key (opsional) |

Tidak ada lagi repo private, `DISCORD_SDK_TOKEN`, atau file `.part*`.
Workflow mode `full` mengunduh ZIP dari release tag `sdk` memakai
`GITHUB_TOKEN` bawaan Actions dan mengekstrak hanya
`discord_partner_sdk.aar` Android-nya.

---

## Bagian 3 — Build FULL dan instal APK

1. **Actions → Build APK → Run workflow** → mode **full**.
2. Jika `DISCORD_APP_ID` belum diisi, workflow gagal dengan pesan
   jelas — isi Secret-nya lalu jalankan lagi.
3. Setelah hijau, unduh artifact `mypresence-apk-full` dan instal
   seperti Bagian 1. Build ini memuat SDK resmi dan Application ID
   kamu.

Setiap push ke `main` yang menyentuh `lib/`, `android/`, atau
`pubspec.yaml` juga otomatis membangun build preview.

---

## Signing key tetap dari HP

Tanpa signing key tetap, setiap build baru (debug signing) tidak bisa
meng-upgrade instalasi lama — kamu harus uninstall dulu, dan
pengaturan/token ikut hilang. Ikuti ini **sekali**, dari HP:

### Langkah 1 — Buat keystore dengan Termux

1. Instal **Termux** dari F-Droid (bukan Play Store, versi Termux
   Play Store sudah tidak dipelihara).
2. Di Termux, ketik:

   ```sh
   pkg update && pkg install openjdk -y
   keytool -genkeypair -v -keystore ~/mypresence-release.jks \
     -alias mypresence -keyalg RSA -keysize 2048 -validity 10000
   ```

   Catat **store password** dan **key password** yang kamu ketik.
   (Jika Termux meminta `JAVA_HOME`, ikuti petunjuknya; `keytool`
   dari paket `openjdk` umumnya langsung bisa dipakai.)

### Langkah 2 — Salin keystore ke repo private (cadangan)

Simpan `~/mypresence-release.jks` di tempat aman (mis. repo private
terpisah atau manajer kata sandi). Jika file ini hilang, **tidak ada
yang bisa menandatangani update** dengan key yang sama lagi.

### Langkah 3 — Kodekan base64 dan isi Secret

```sh
base64 -w0 ~/mypresence-release.jks > ~/mypresence-release.b64
# Bila Termux tidak punya flag -w0:
# base64 ~/mypresence-release.jks | tr -d '\n' > ~/mypresence-release.b64
```

Buka file `.b64` di Termux (`nano ~/mypresence-release.b64`), salin
seluruh isinya (satu baris panjang), lalu di GitHub isi Secret:

- `KEYSTORE_BASE64` = isi file `.b64`
- `KEYSTORE_PASSWORD` = store password dari Langkah 1
- `KEY_ALIAS` = `mypresence`
- `KEY_PASSWORD` = key password dari Langkah 1

Jalankan workflow mode `full` lagi: artifact menjadi
`MyPresence-full-release-*.apk`. Ke depannya instal APK baru di atas
instalasi lama — tidak perlu uninstall.

> Bila Secret keystore belum diisi, workflow tetap membangun
> `*-debug-*.apk` yang bisa diuji, tetapi tidak bisa di-upgrade.

---

## Bagian 4 — Pakai aplikasi di HP

1. **Login dulu** (wajib): tab **Akun** → **Hubungkan dengan Discord**.
   Discord akan membuka aplikasi/browser untuk persetujuan; setelah
   kembali ke MyPresence, status menjadi terhubung. Tombol
   **Putuskan Akun** menghapus token dan memutuskan sesi.
   Token diperbarui otomatis (`Client::RefreshToken`) sebelum
   kedaluwarsa; bila gagal, aplikasi meminta masuk lagi.
2. Tab **Izin**: akses penggunaan (wajib), notifikasi (Android 13+),
   pengecualian penghemat baterai.
3. Tab **Aplikasi**: cari aplikasi, aktifkan toggle (default
   **semua mati**). Ketuk baris untuk mode Otomatis atau Custom
   (pratinjau sebelum disimpan).
4. Tab **Beranda**: tombol uji, lalu aktifkan **Foreground service**.
   Status berganti mengikuti aplikasi dan hilang saat kembali ke
   layar utama.
5. **Pengaturan**: ekspor/impor JSON.

---

## Bagian 5 — Peta tahap & status pengujian

Kerja dilakukan bertahap dan **berhenti di akhir tiap tahap** menunggu
hasil tes/log dari HP. Status di bawah diperbarui setiap tahap.

| Tahap | Isi | Status |
|-------|-----|--------|
| 1 | Build full + login PKCE + tombol “Playing Test” muncul di Discord | 🔧 Build **full** lolos CI (run 51290598934, artifact `mypresence-apk-full`); menunggu uji di HP. APK saat ini masih *debug signing* — isi Secret keystore (Bagian Signing) lalu jalankan ulang agar jadi *release signing* |
| 2 | Tes minimize + tipe selain Playing | ⏳ Menunggu Tahap 1 |
| 3 | Deteksi otomatis (service, timer, hemat baterai) | ⏳ Menunggu Tahap 2 |
| 4 | Mode custom penuh | ⏳ Menunggu Tahap 3 |
| 5 | Ikon aplikasi, layar awal, rapikan UI, versi 1.0.0 | ⏳ Menunggu Tahap 4 |

### Tahap 1 — tes yang diminta

1. Instal build **FULL** (Bagian 3), pastikan `DISCORD_APP_ID` terisi
   dan Public Client aktif di Portal.
2. Tab **Akun** → **Hubungkan dengan Discord** → setujui di Discord.
   Status harus berubah menjadi “terhubung”.
3. Tab **Beranda** → **“Uji: Playing Test”**.
   - Sukses: pesan “Terkirim ke Discord…”. Periksa profil lewat
     teman (tombol tidak terlihat dari profil sendiri).
4. Tekan **“Hapus Status”** — status hilang dari Discord.
5. Tekan tombol uji lagi — status muncul kembali.

Jika gagal, kirimkan saya log run GitHub Actions dan/atau teks error
yang muncul di aplikasi. Periksa urutan: SDK terpasang? →
Application ID terisi? → internet? → Discord terpasang? → sudah
login? Semua ditampilkan di kartu “Status koneksi” Beranda.

**Belum diuji**: login PKCE di perangkat nyata, publikasi presence
(“Playing Test” muncul di Discord), dan build release dengan keystore
tetap. SDK tidak bisa diunduh di lingkungan pengembangan ini (host
release-assets diblokir), tetapi workflow CI mencetak manifest AAR dan
tanda tangan `discordpp.h` ke issue #2 saat build gagal, sehingga
kompatibilitas kode dengan header SDK 1.11.25943 yang sebenarnya sudah
terverifikasi lewat kompilasi bridge FULL di CI.

**Yang sudah terbukti di CI**:
- Build preview (stub native, tanpa AAR) lolos end-to-end.
- Build **full** (SDK diunduh dari release tag `sdk`, bridge FULL
  dikompilasi terhadap `discordpp.h` asli) lolos — run 51290598934,
  artifact `mypresence-apk-full` (±91 MB), masih *debug signing*.

---

## Fitur

| # | Fitur | Status |
|---|-------|--------|
| 1 | Daftar aplikasi terpasang (ikon, nama, pencarian, on/off, default off) | ✅ |
| 2 | Deteksi foreground dengan `UsageStatsManager` | ✅ |
| 3 | Foreground service native, status berganti/hilang | ✅ |
| 4 | Mode Otomatis & Custom (4 tipe, foto, timer, ≤2 tombol) | ✅ |
| 5 | Pratinjau sebelum disimpan | ✅ |
| 6 | Login OAuth2 PKCE wajib (scope presence, auto-refresh, Putuskan Akun) | ✅ (belum diuji di HP) |
| 7 | Penyimpanan lokal + ekspor/impor JSON | ✅ |
| 8 | Panduan izin: penggunaan, notifikasi, baterai | ✅ |
| 9 | Tema gelap Discord, bahasa Indonesia | ✅ |

## Arsitektur teknis

```
Flutter/Dart (UI, model, preview)
  │ MethodChannel "id.mypresence.app/discord" + ".../system"
  ▼
Kotlin: MainActivity, DiscordNative, PresenceService
  │ JNI
  ▼
C++: discord_bridge.cpp  ──▶ discordpp::Client (prefab dari AAR)
         SetApplicationId + UpdateRichPresence (tanpa Connect)
         discordpp::RunCallbacks() dipompa thread 50 ms
```

- Presence **tanpa login**: `Client::SetApplicationId` +
  `Client::UpdateRichPresence` (Android sejak Social SDK 1.10).
  Login opsional memakai `CreateAuthorizationCodeVerifier` →
  `Authorize` → `GetToken` → `UpdateToken` + `Connect`, redirect
  `discord-<APP_ID>:/authorize/callback`.
- AAR bersifat proprietary dan **tidak** disimpan di Git. Tanpa AAR,
  CMake membangun stub JNI yang sama tetapi melaporkan
  `sdkAvailable=false` — build tetap berhasil, tidak berpura-pura
  terhubung.
- Tidak ada token akun, kata sandi, atau self-bot di mana pun.

Referensi resmi:

- https://docs.discord.com/developers/discord-social-sdk/development-guides/setting-rich-presence
- https://docs.discord.com/developers/discord-social-sdk/development-guides/account-linking-on-mobile
- https://docs.discord.com/developers/discord-social-sdk/core-concepts/mobile
- https://discord.com/developers/docs/social-sdk/classdiscordpp_1_1Client.html

## Menjalankan di komputer (opsional)

```bash
flutter pub get
flutter analyze && flutter test
# Letakkan AAR di android/app/libs/ lalu:
DISCORD_APP_ID=<id> flutter build apk --debug
```

## Masalah umum

| Gejala | Periksa |
|--------|---------|
| Beranda: "PREVIEW — tanpa SDK" | Build ini tanpa AAR. Gunakan mode `full` (SDK dari release tag `sdk`). |
| Tombol uji: "Gagal terkirim" | SDK terpasang? ID terisi? Discord masuk? Izin penggunaan? |
| Status hilang saat layar mati | Pengecualian penghemat baterai belum dikecualikan (tab Izin). |
| Daftar aplikasi kosong | `QUERY_ALL_PACKAGES` tidak terpasang / build lama. |
| Login gagal | Public Client belum aktif atau redirect URI salah di Portal. |
| Workflow mode full gagal | Secret/variable Bagian 2.4 belum lengkap atau token kedaluwarsa. |
