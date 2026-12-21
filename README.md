# Homelab — Dokumentasi Server

Dokumentasi untuk server homelab milik **Kuusetsu23**, berjalan di atas Ubuntu-based (KDE neon 24.04 Testing) dengan **CasaOS**, **Docker**, dan sejumlah layanan media/home automation.

> Dokumen ini dibuat pada **21 Desember 2026** dan disusun dari kondisi nyata server pada saat itu. Tidak ada password, token, kunci privat, atau file `.env` yang disimpan di repositori ini. Jika Anda menambahkan konfigurasi, gunakan file contoh (`.env.example`) dan jangan commit nilai aslinya.

---

## 1. Apa ini server ini?

Server ini berfungsi sebagai:

- **Media server** — Jellyfin untuk film/anime/TV/music
- **Home automation** — Home Assistant + ESPHome (kontrol perangkat)
- **Game server** — Crafty (manajemen Minecraft) dengan data di disk terpisah
- **Server aplikasi/rutin** — CasaOS sebagai layanan managemen dan pintu utama
- **VPN mesh** — Tailscale untuk akses remote aman
- **Desktop** — KDE neon untuk penggunaan sehari-hari, plus RustDesk untuk remote desktop

Server **bukan** cloud dan **tidak** punya BGP/domain statis yang didokumentasikan. Akses dari internet sebaiknya lewat Tailscale (atau tunnel yang dikonfigurasi dengan benar), bukan pembukaan port langsung.

---

## 2. Spesifikasi

| Komponen | Keterangan |
|---|---|
| CPU | Intel Core i5-6500T @ 2.50 GHz, 4 core / 4 thread (tanpa hyperthreading) |
| Arsitektur | x86_64 |
| RAM | 7,6 GiB (swap ~511 MiB) |
| GPU | Tidak ada NVIDIA; tidak ada `nvidia-smi` |
| OS | KDE neon Testing 24.04 (base Ubuntu noble), kernel `7.0.0-38` |
| Init | systemd |
| Hostname | `server` |
| Timezone | Asia/Makassar (WITA, +0800) |
| Boot | UEFI, `/boot/efi` 300 MB (vfat), root ext4 |
| Disk OS | `/dev/sda` ~119 GB (`/dev/sda2` ~117 GB, ext4) |
| Disk data | NVMe `~469 GB` (`/dev/nvme0n1p1`, ext4) di-mount di `/mnt/Storage1` |
| Swap | `/swapfile` |
| Jaringan LAN | `eno1`, `localhost` (LAN lokal), gateway LAN lokal |
| Tailscale | `localhost` (interface `tailscale0`) |
| IP publik | Dinamis, ISP Telkom Indonesia; **tidak dicatat di repo** |

Catatan: disk OS dan disk data terpisah. `/mnt/Storage1` bukan entri `/etc/fstab` — pastikan tetap ter-mount saat boot (lihat `docs/05-operasi.md`).

---

## 3. Peta layanan

| Layanan | Port / alamat | Fungsi | Status |
|---|---|---|---|
| CasaOS gateway | `http://localhost/` (`:80`) | Pintu managemen CasaOS | Aktif |
| Home Assistant | `:8123` | Automasi rumah, integrasi ESPHome | Aktif (container) |
| Jellyfin | `:8097` (HTTP), `:8921` (HTTPS), `:1901` (DLNA), `:7359` (discovery) | Media server | Aktif (container) |
| Crafty | `:8124` (UI), `:8443` (HTTPS), UDP `:19132`, rentang `:25500-25600` | Manajemen server Minecraft | Aktif (container) |
| ESPHome | `:6052` | Compiler/kontrol firmware ESPHome | Aktif (container, host network) |
| Tailscale | `localhost` | VPN mesh / akses remote | Aktif (container + tailscaled) |
| SSH | `:22` | Akses shell aman (key untuk root) | Aktif |
| Samba | `:139`, `:445` | Berbagi file | Aktif |
| CUPS | `:631` | Penjadwal printer | Aktif |
| RustDesk | port dinamis | Remote desktop desktop | Aktif |
| Cloudflare Tunnel | — | Tunnel publish ke internet | — |


Port yang bebas setelah pembersihan: `8080` dan `3306` tidak lagi listen.

---

## 4. Struktur repositori

```
.
├── README.md
├── docs/
│   ├── 01-arsitektur.md
│   ├── 02-layanan.md
│   ├── 03-docker-casaos.md
│   ├── 04-jaringan-keamanan.md
│   ├── 05-operasi.md
│   ├── 06-backup-pemulihan.md
│   ├── 07-troubleshooting.md
│   └── 08-changelog.md
├── scripts/
│   └── health.sh
└── .gitignore
```

