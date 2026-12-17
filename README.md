# talangin.

Shared expenses, settled simply.

Aplikasi kolaboratif lintas platform (Flutter + Riverpod + GoRouter + Drift/SQLite + Supabase) untuk mencatat pengeluaran bersama secara terpisah antara pembayar dan peserta tanggungan, menghitung saldo bersih berbasis integer rupiah, serta menyusun rekomendasi transfer penyelesaian.

## Arsitektur & Struktur Proyek

```text
lib/
  main.dart
  app/                # TalanginApp, GoRouter guards, realtime & sync coordinator
  theme/              # Palet editorial Paper/Ink/Terracotta/MutedBlue/DustyRose & tipografi Manrope/Inter
  core/
    database/         # Drift/SQLite schema, local seed service
    network/          # Supabase config, RemoteDataSource, Connectivity, SyncOutbox engine
    errors/           # Typed exceptions (Forbidden, SyncConflict, InvitationExpired, dll.)
    utils/            # Integer Rupiah formatter, date formatter, validators, export formatter
    widgets/          # EditorialCard, TalanginButton, StatusPill, MemberAvatar, SyncBanner
  shared/
    enums/
    extensions/
  features/
    auth/             # Onboarding, login, registrasi, akun demo lokal
    profiles/         # Profil pengguna, preferensi, tema, pengaturan & ekspor
    groups/           # Beranda grup, switcher, buat/edit grup
    members/          # Daftar anggota, peran admin/anggota, arsip/penggantian anggota
    invitations/      # Pencarian username (tanpa bocor email), kode undangan, persetujuan
    expenses/         # Tambah/ubah/hapus pengeluaran, pembagian sama rata & nominal khusus, riwayat terpisah
    balances/         # Kalkulator saldo bersih, penelusuran asal angka, greedy matching
    settlements/      # Rekomendasi transfer, pelunasan penuh/sebagian, pembatalan

supabase/
  migrations/001_initial_schema.sql
  seed.sql
```

## Menjalankan Aplikasi

### 1. Mode Lokal SQLite (tanpa perlu konfigurasi server)

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter run
```

Pada layar masuk, Anda bisa mendaftarkan akun baru atau menekan **Buka contoh grup (Bandung)** untuk langsung mencoba skenario 4 anggota (`@andi`, `@bima`, `@citra`, `@dimas`) dengan total pengeluaran `Rp560.000`.

### 2. Mode Supabase Cloud (Auth + PostgreSQL + RLS + Realtime)

1. Jalankan SQL migration [supabase/migrations/001_initial_schema.sql](supabase/migrations/001_initial_schema.sql) di Supabase SQL Editor proyek Anda.
2. Jalankan aplikasi dengan konfigurasi environment:

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_ANON_KEY
```

## Pengujian

```bash
flutter analyze
flutter test
```
