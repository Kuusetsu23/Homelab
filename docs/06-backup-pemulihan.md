# 06 — Cadangan & Pemulihan

## 1. Kondisi sekarang

- **Tidak ada cadangan otomatis yang aktif.** Tidak ada cron/systemd timer backup aplikasi.
- `/mnt/Storage1/Backup` (≈22 GB) berisi arsip/ISO manual (termasuk file ISO dan data lain). Ini **bukan** cadangan terpusat konfigurasi server dan tidak dijamin konsisten.
- Backup manual `~/backupbatch` + `~/backupbatch.zip` (arsip container dari 27 Oktober 2026) **sudah dihapus** pada 21 Desember 2026. Jangan menganggap ada salinan.
- Database `laundry` di-drop dan backup-nya dihapus; tidak ada sisa yang diketahui.

Konsekuensi: jika server rusak hari ini, konfigurasi/container/data aplikasi butuh rekonstruksi manual. Prioritas utama: buat cadangan otomatis sebelum menambah layanan baru.

---

## 2. Apa yang perlu dicadangkan

| Data | Lokasi | Kenapa penting | Metode |
|---|---|---|---|
| Konfigurasi aplikasi | `/DATA/AppData` (HA, Jellyfin, ESPHome, dll.) | Pengaturan, database internal, user | Arsip/backup file atau volume |
| Docker volume named | 26 volume (`docker volume ls`) | Data container yang bukan bind mount | Salin volume via helper/tar |
| Data Minecraft | `/mnt/Storage1/crafty`, `/mnt/Storage1/minecraft-data` | World/server | Arsip saat server berhenti/ konsisten |
| Config CasaOS | `/etc/casaos` | Gateways/managemen | Arsip (sebagian berisi nilai rahasia; enkripsi) |
| Sistem | `/etc/fstab`, unit systemd, `/etc/hosts`, daftar paket | Rekonstruksi | `apt list --installed`, arsip selektif |
| Immich (opsional) | `/DATA/Storage1/immich` | Sisa data aplikasi tidak aktif | Only if still needed |
| Media/library | `/mnt/Storage1/Jellyfin` | File konten (bisa besar) | Terpisah; bisa ulang sumber/sumber |
| Image/container | containerd | Bisa di-pull ulang | Umumnya tidak perlu dicadangkan |

Yang **tidak** wajib: `/var/log`, `/tmp`, cache, container image (bisa di-pull), dan media yang tidak irreplaceable.

---

## 3. Prinsip

- **3-2-1**: 3 salinan, 2 media/lokasi berbeda, 1 di luar lokasi.
- Enkripsi cadangan yang berisi data pribadi/konfigurasi; jangan taruh kunci di lokasi yang sama.
- Uji restore secara berkala — cadangan yang belum diuji dianggap belum terjamin.
- Retensi jelas (mis. harian/mingguan/bulanan) dan monitoring kegagalan backup.
- Konsistensi: hentikan/contain checkpoint untuk database yang transaksional bila memungkinkan; untuk file, hindari mengarsipkan saat ditulis.

---

## 4. Metode (contoh, bukan kewajiban)

### A. Arsip file/volume dengan restic/borg ke eksternal/NAS

Contoh pola (isi `REPO`, path, dan credential di lingkungan, bukan di repo):

```bash
restic init --repo sftp:backup-host:/srv/homelab
restic backup /DATA/AppData /mnt/Storage1/crafty /mnt/Storage1/minecraft-data /etc/casaos
restic forget --keep-daily 7 --keep-weekly 4 --keep-monthly 6 --prune
restic check
```

Untuk volume Docker (contoh konsep): jalankan helper container yang mount volume dan `/tmp`, lalu arsipkan isinya; atau matikan container dan arsipkan path volume. Jangan menyalin file yang sedang ditulis tanpa konsistensi.

### B. Tar langsung (sederhana, untuk ukuran kecil)

```bash
sudo tar czf /mnt/Storage1/backup-appdata-$(date +%F).tar.gz -C /DATA AppData
```

Ini tidak konsisten untuk database yang aktif; untuk HA/Jellyfin database, utamakan fitur export/snapshot aplikasi atau hentikan layanan sementara.

### C. CasaOS

Cek fitur backup di CasaOS (jika tersedia pada build Anda) untuk aplikasi/domain; tetap verifikasi hasilnya dan simpan di media berbeda. Jangan mengandalkan satu tombol tanpa uji restore.

### D. Salinan eksternal/USB

Untuk mini cadangan, salin ke USB/NAS lain; pastikan media berbeda dari server. Rotate dan verifikasi isi.

---

## 5. Yang sebaiknya tidak dicadangkan / dicadangkan dengan hati-hati

- Image/container: bisa di-pull; cadangkan lebih penting untuk config/volume.
- Media besar: cadangkan terpisah sesuai kebutuhan; jangan campur dengan backup kecil sehingga retensi menyulitkan.
- Kunci privasi SSH/token: kalau perlu cadangan, simpan terenkripsi dan terpisah; jangan di repo publik.
- `/var/lib/containerd`: besar dan regenerable; kecuali butuh image khusus unavailable.

---

## 6. Prosedur pemulihan (kerangka)

1. **Tetap tenang, jangan menimpa data lama.** Catat versi/date cadangan.
2. Pisahkan masalah: disk, jaringan, container, konfigurasi, atau data.
3. Pulihkan dari titik balik terbaru yang benar; buat "cadangan sebelum pulih" dari kondisi yang tersisa.
4. Untuk container: hentikan container, pulihkan volume/path data, pastikan izin/pemilik, mulai, cek log.
5. Untuk config: pulihkan `/DATA/AppData/...`, jalankan aplikasi, buka log dan periksa migrasi.
6. Untuk Minecraft: hentikan server, pulihkan world/data ke path yang benar, mulai, verifikasi join.
7. Untuk HA: pulihkan config/database sesuai yang didukung versi; jangan campur versi DB dengan versi HA yang tidak sesuai.
8. Untuk CasaOS: pulihkan config/gateway, periksa layanan, lalu aplikasi.
9. Uji fungsi (login, putar media, game join, perangkat terdeteksi), bukan hanya "service up".
10. Catat apa yang dipulihkan dan perbaiki akar masalah.

Perintah bersifat contoh; sesuaikan nama container/volume. Jangan menjalankan `docker volume prune` sebagai bagian pemulihan — itu bisa menghapus data yang justru dipulihkan.

---

## 7. Catatan khas

- `/mnt/Storage1` tanpa entri fstab: setelah reboot, pastikan ter-mount sebelum memulai Jellyfin/Crafty; cadangan path yang kosong akan menyesatkan.
- `recreate.sh` memuat kredensial lama dan container lama (Immich/piper). Jangan gunakan langsung sebagai prosedur resmi; samakan dengan kondisi sekarang dan hapus rahasia.
- Data Immich di `/DATA/Storage1/immich` mungkin sisa dari rencana lama; periksa apakah masih diperlukan sebelum dipulihkan/dihapus.
- Jika memulihkan ke server baru: catat UUID disk, network, Tailscale node, dan image versi; repo docs ini membantu, tetapi versi image sebaiknya dicatat di cadangan/lokasi terpisah.
