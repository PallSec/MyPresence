# Folder SDK Discord Social SDK

Letakkan file berikut di folder ini (di samping README ini):

```
android/app/libs/discord_partner_sdk.aar
```

## Cara mendapatkannya

1. Buka Discord Developer Portal → aplikasi kamu (yang Social SDK-nya
   sudah diaktifkan).
2. Di sidebar, buka **Discord Social SDK → Downloads**.
3. Unduh paket Android **C++ (standalone)** versi **1.10 atau lebih baru**.
4. Ekstrak ZIP-nya dan ambil `lib/release/discord_partner_sdk.aar`
   (jangan pakai folder `debug` — ukurannya ~150 MB per ABI).
5. Salin file tersebut ke folder ini.

## Aturan penting

- **Jangan pernah commit AAR ke Git** (termasuk repo public ini). File
  sudah dikecualikan lewat `.gitignore`. SDK adalah properti Discord dan
  hanya boleh didistribusikan sebagai bagian dari aplikasi.
- Untuk build lewat GitHub Actions, jangan unggah AAR ke repo public.
  Buat **repo private terpisah** (mis. `MyPresence-SDK`), unggah AAR
  ke sana (jika > 25 MB, bagi menjadi `discord_partner_sdk.aar.part01`,
  `.part02`, …), lalu atur secret/variable di repo aplikasi — lihat
  bagian *Build lewat GitHub Actions* di `README.md` utama.
- Jika AAR tidak ada, build tetap berhasil sebagai **preview**: UI,
  daftar aplikasi, dan deteksi foreground jalan, tetapi tidak ada yang
  dikirim ke Discord dan status di Beranda menunjukkannya secara jelas.
