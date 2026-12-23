# Folder SDK Discord Social SDK

File yang dibutuhkan saat build FULL:

```
android/app/libs/discord_partner_sdk.aar
```

## Cara memperolehnya

- **Lewat GitHub Actions (normal)**: workflow mode `full` mengunduh
  `DiscordSocialSdk-1.11.25943.zip` dari **GitHub Release tag `sdk`**
  di repo ini memakai `GITHUB_TOKEN`, lalu mengekstrak hanya
  `discord_partner_sdk.aar` Android-nya ke folder ini. Kamu tidak
  perlu mengunduh apa pun.
- **Lokal (opsional)**: unduh paket Android C++ versi 1.10+ dari
  Discord Developer Portal, ambil `lib/release/discord_partner_sdk.aar`
  (bukan folder `debug`), lalu salin ke folder ini.

## Aturan penting

- **Jangan pernah commit AAR ke Git.** File sudah dikecualikan lewat
  `.gitignore`. SDK adalah properti Discord dan hanya boleh
  didistribusikan sebagai bagian dari aplikasi.
- Jika AAR tidak ada, build tetap berhasil sebagai **preview**: UI dan
  deteksi foreground jalan, tetapi tidak ada yang dikirim ke Discord
  dan status di Beranda menunjukkannya secara jelas.
