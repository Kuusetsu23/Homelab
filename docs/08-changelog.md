# 08 — Changelog

## 2026-12-21 — dokumentasi dibuat + pembersihan

### Dokumentasi
- Membuat repositori dokumen ini (README, arsitektur, layanan, Docker/CasaOS, jaringan/keamanan, operasi, backup/pemulihan, troubleshooting, changelog).
- Dokumen disusun dari kondisi server saat itu; tidak memuat password/token/kunci.

### Perawatan server
- Vacuum journal (≈3,2 GB → ~475 MB).
- Menghapus cache pengguna (`pip`, `node-gyp`, `mozilla`, `electron`, `appstream`, `thumbnails`).
- Docker image prune (dangling dan image tanpa container).
- Menghapus `~/backupbatch` (11 GB) dan `~/backupbatch.zip` (4,9 GB) — arsip container 27 Oktober 2026, bukan cadangan aktif.
- Menghapus aplikasi Laravel laundry + database `laundry`, lalu mematahkan nginx dan MySQL (paket `nginx`, `nginx-common`, `mysql-server*`), serta datadir MySQL.
- Disk: 84% → 63% → 49% (free ±19 GB → ±57 GB) setelah tahap pembersihan.

### Konsekuensi yang perlu diingat
- Port 8080 (nginx) dan 3306 (MySQL) tidak lagi listen.
- `php8.3-fpm` masih aktif tapi tidak ada situs nginx.
- Tidak ada cadangan otomatis; `/mnt/Storage1` tetap tanpa entri fstab.
- Container lama (ollama, faster-whisper, kokoro-tts, adguard-home) masih ada dalam status berhenti; image/data tersimpan.
