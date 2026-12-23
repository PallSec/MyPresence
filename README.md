# MyPresence

Aplikasi Android yang menampilkan aplikasi yang sedang kamu buka sebagai
**Discord Rich Presence** — tanpa login di MyPresence dan tanpa token
akun Discord.

- Flutter (Dart) + Kotlin + JNI/C++
- Discord Social SDK resmi **1.10+** (Android, presence tanpa login
  lewat RPC ke aplikasi Discord yang terpasang)
- Minimal Android 7.0 (API 24)
- Foreground service native: status tetap muncul saat diminimize,
  berganti saat pindah aplikasi, dan hilang saat kembali ke layar utama
- Bahasa Indonesia, tema gelap ala Discord
- APK di-build lewat **GitHub Actions** (tidak perlu komputer)

> **Penting:** APK yang di-build dari repo ini tanpa file SDK adalah
> **build preview** — UI dan deteksi aplikasi jalan, tetapi tidak ada
> yang dikirim ke Discord. Untuk mengirim presence, ikuti Bagian 2
> (repo private + SDK resmi).

---

## Daftar isi

1. [Daftar isi](#daftar-isi)
2. [Bagian 1 — Build pertama (preview, 5 menit, dari HP)](#bagian-1--build-pertama-preview-5-menit-dari-hp)
3. [Bagian 2 — Siapkan Application ID & SDK resmi (repo private)](#bagian-2--siapkan-application-id--sdk-resmi-repo-private)
4. [Bagian 3 — Build FULL dan instal APK](#bagian-3--build-full-dan-instal-apk)
5. [Bagian 4 — Pakai aplikasi di HP](#bagian-4--pakai-aplikasi-di-hp)
6. [Bagian 5 — Pengujian Tahap 1 (wajib)](#bagian-5--pengujian-tahap-1-wajib)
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

## Bagian 2 — Siapkan Application ID & SDK resmi (repo private)

### 2.1 Buat aplikasi Discord

1. Buka https://discord.com/developers/applications di browser HP.
2. **New Application** → beri nama `MyPresence` → buat.
3. Salin **Application ID** (angka panjang) — ini **bukan** secret dan
   **bukan** token. Simpan sementara di catatan HP.
4. Di sidebar aplikasi, buka **Discord Social SDK** dan ikuti alur
   pengaktifan (Getting Started) bila diminta.
5. Tab **OAuth2 → Redirects**: tambahkan
   `discord-<APPLICATION_ID>:/authorize/callback`
   (ganti `<APPLICATION_ID>` dengan ID kamu). Wajib untuk login
   opsional. Simpan perubahan.
6. Untuk login opsional: aktifkan **Public Client** di tab OAuth2.
   (Presence tanpa login tidak butuh langkah ini.)

### 2.2 Unduh SDK resmi

1. Di aplikasi yang sama, buka **Discord Social SDK → Downloads**.
2. Unduh paket **Android (C++ standalone), versi 1.10 atau lebih baru**.
3. Ekstrak ZIP-nya, lalu ambil **`lib/release/discord_partner_sdk.aar`**
   (jangan folder `debug` — ukurannya ~150 MB per ABI).
4. Simpan file `.aar` di HP. Jangan unggah ke repo public.

### 2.3 Buat repo PRIVATE untuk SDK

1. Di GitHub (HP), buat repository baru: **Private**, nama bebas,
   misalnya `MyPresence-SDK`. Jangan centang "Initialize with README"
   pun boleh.
2. Unggah `discord_partner_sdk.aar` ke repo private itu.
   - Ukuran AAR biasanya > 25 MB, jadi GitHub web menolak unggahan
     langsung. Pecah dulu menjadi bagian 20 MB:
     `discord_partner_sdk.aar.part01`, `.part02`, … — workflow akan
     menggabungkannya secara otomatis. (Di HP tanpa komputer ini sulit;
     alternatif: unggah lewat aplikasi GitHub Desktop atau minta bantuan
     seseorang mengunggah AAR utuhnya sekali. Struktur repo private yang
     sama tetap dipakai.)
3. Buat **fine-grained personal access token** (Settings GitHub →
   Developer settings → Personal access tokens → Fine-grained tokens):
   - Resource owner: akun kamu
   - Repository access: **only** repo private SDK itu
   - Permission: **Contents: Read-only**
   - Masa berlaku: pendek (mis. 30–90 hari) — perbarui bila kedaluwarsa.
   Simpan tokennya di catatan HP. **Jangan pernah bagikan token ini.**

### 2.4 Isi Secret & Variable di repo aplikasi

Di repo **MyPresence** (bukan repo SDK):

1. **Settings → Secrets and variables → Actions → Secrets**, tambahkan:
   - `DISCORD_APP_ID` = Application ID dari Portal
   - `DISCORD_SDK_TOKEN` = token fine-grained dari 2.3
2. Tab **Variables**, tambahkan:
   - `DISCORD_SDK_PRIVATE_REPO` = `username/MyPresence-SDK`
   - (opsional) `DISCORD_SDK_ASSET` = `discord_partner_sdk.aar`
     bila nama file di repo private berbeda.

> Application ID juga bisa dipakai sebagai Secret (sesuai permintaan)
> — workflow tidak pernah mencetak nilainya ke log.

---

## Bagian 3 — Build FULL dan instal APK

1. **Actions → Build APK → Run workflow** → mode **full**.
2. Jika konfigurasi kurang, workflow gagal dengan pesan jelas
   (mis. "Mode full butuh DISCORD_SDK_TOKEN…") — perbaiki Bagian 2.4.
3. Setelah hijau, unduh artifact `mypresence-apk-full` dan instal
   seperti Bagian 1. Build ini **memuat SDK resmi** dan
   Application ID kamu.

Setiap push ke `main` yang menyentuh `lib/`, `android/`, atau
`pubspec.yaml` juga otomatis membangun build preview.

---

## Bagian 4 — Pakai aplikasi di HP

1. Buka **MyPresence** → tab **Izin**.
   - Beri **Akses penggunaan** (wajib).
   - Izinkan **Notifikasi** (Android 13+).
   - Set **pengecualian penghemat baterai** ke "Tidak dibatasi".
   - Pastikan aplikasi **Discord terpasang dan masuk**.
2. Tab **Aplikasi**: cari aplikasi, lalu aktifkan toggle (default
   **semua mati**). Ketuk baris untuk mengatur mode:
   - **Otomatis**: nama asli aplikasi, Playing, timer, gambar default.
   - **Custom**: tipe (Playing, Listening, Watching, Competing), nama,
     judul, keterangan, link foto besar/kecil, timer on/off,
     maksimal 2 tombol.
   - Pratinjau muncul sebelum disimpan.
3. Tab **Beranda**: aktifkan **Foreground service**, lalu buka
   aplikasi yang sudah diaktifkan. Status muncul di Discord dan
   berubah mengikuti aplikasi; kembali ke layar utama untuk
   menghapusnya.
4. **Pengaturan**: ekspor/impor konfigurasi JSON. Login Discord
   opsional ada di tab **Akun** (OAuth2 PKCE resmi).

---

## Bagian 5 — Pengujian Tahap 1 (wajib)

Tahap 1 adalah satu tombol "Playing Test" + verifikasi service.

1. Instal build **FULL** (Bagian 3) dan lengkapi izin (Bagian 4).
2. Di **Beranda**, tekan **"Uji: Playing Test"**.
   - Sukses: pesan "Terkirim ke Discord…". Periksa profil Discord
     (minta teman melihat, karena tombol tidak terlihat dari profil
     sendiri).
3. **Minimize** MyPresence, buka aplikasi lain, lalu tekan **Home**
   lagi — status tetap ada. Buka aplikasi lain yang diaktifkan di
   tab Aplikasi — status berganti.
4. Uji tipe lain: ganti chip ke **Listening**, **Watching**, dan
   **Competing**, tekan tombol uji untuk masing-masing, dan
   konfirmasi labelnya berubah di Discord.
5. Tekan **"Hapus Status"** — status hilang dari Discord.
6. Tekan tombol **"Uji: Playing Test"** lagi — status muncul kembali.

Catatan kejujuran: tahap ini tidak bisa diverifikasi otomatis di
CI (butuh HP + aplikasi Discord yang masuk). Jika gagal di HP,
periksa urutan: SDK terpasang di build ini? → Application ID terisi?
→ Discord terpasang & masuk? → izin akses penggunaan diberikan?
→ service berjalan? Semua ditampilkan di kartu "Status koneksi".

---

## Fitur

| # | Fitur | Status |
|---|-------|--------|
| 1 | Daftar aplikasi terpasang (ikon, nama, pencarian, on/off, default off) | ✅ |
| 2 | Deteksi foreground dengan `UsageStatsManager` | ✅ |
| 3 | Foreground service native, status berganti/hilang | ✅ |
| 4 | Mode Otomatis & Custom (4 tipe, foto, timer, ≤2 tombol) | ✅ |
| 5 | Pratinjau sebelum disimpan | ✅ |
| 6 | Tanpa login (RPC via Discord terpasang) + OAuth2 PKCE opsional | ✅ |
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
| Beranda: "PREVIEW — tanpa SDK" | Build ini tanpa AAR. Gunakan mode `full` + repo private (Bagian 2). |
| Tombol uji: "Gagal terkirim" | SDK terpasang? ID terisi? Discord masuk? Izin penggunaan? |
| Status hilang saat layar mati | Pengecualian penghemat baterai belum dikecualikan (tab Izin). |
| Daftar aplikasi kosong | `QUERY_ALL_PACKAGES` tidak terpasang / build lama. |
| Login gagal | Public Client belum aktif atau redirect URI salah di Portal. |
| Workflow mode full gagal | Secret/variable Bagian 2.4 belum lengkap atau token kedaluwarsa. |
