# 01 — Arsitektur

## 1. Gambaran umum

```mermaid
flowchart TB
    subgraph Internet["Internet / ISP"]
        NET["Dinamis IP publik (Telkom)"]
    end

    subgraph Router["LAN lokal"]
        GW["Gateway LAN lokal"]
    end

    subgraph Server["Server — hostname: server"]
        OS["Linux KDE neon 24.04 Testing<br/>systemd, NetworkManager, Tailscale"]
        CASA["CasaOS native<br/>gateway :80 + layanan intern"]
        DOCKER["Docker + containerd<br/>overlayfs"]
        HA["Home Assistant :8123"]
        JF["Jellyfin :8097/:8921/:1901/:7359"]
        CRAFTY["Crafty :8124/:8443/UDP 19132/25500-25600"]
        ESP["ESPHome :6052"]
        TS["Tailscale (alamat disamarkan)"]
        RD["RustDesk (port dinamis)"]
        OS --- CASA
        OS --- DOCKER
        DOCKER --> HA
        DOCKER --> JF
        DOCKER --> CRAFTY
        DOCKER --> ESP
        DOCKER --> TS
        OS --- RD
    end

    subgraph Storage["Penyimpanan"]
        OS_DISK["/dev/sda2 ~117 GB<br/>OS + /DATA (~54 GB dipakai)"]
        NVMe["/dev/nvme0n1p1 ~469 GB<br/>/mnt/Storage1 (~269 GB dipakai)"]
    end

    NET -.->|Tailscale / tunnel (jika dikonfigurasi)| TS
    GW --- OS
    HA --> ESP
    JF --> NVMe
    CRAFTY --> NVMe
    OS --> OS_DISK
    OS --> NVMe
```

Akses jarak jauh disarankan melalui **Tailscale**, bukan pembukaan port ke internet. Cloudflare Tunnel di server ada sebagai service tetapi belum dikonfigurasi (lihat `04-jaringan-keamanan.md`).

---

## 2. Hardware

| Komponen | Detail |
|---|---|
| CPU | Intel Core i5-6500T, 4 core/4 thread, 2.50 GHz |
| RAM | 7,6 GiB total; swap ~511 MiB |
| GPU | Tidak ada NVIDIA; proses video/transcoding bergantung CPU/integrated |
| OS disk | `/dev/sda` ~119 GB: EFI 300 MB + root ext4 ~117 GB |
| Data disk | `/dev/nvme0n1p1` ~469 GB ext4, mount `/mnt/Storage1` |
| Network | `eno1` (LAN lokal; alamat server `localhost`); interface Docker dan Tailscale tambahan |
| Lokalitas | Indonesia (ISP Telkom Indonesia); IP publik dinamis |

Catatan: i5-6500T adalah CPU generasi lama tanpa hyperthreading. Beban transoding video Jellyfin dan model LLM (Ollama) akan bergantung CPU dan bisa lambat. Tidak ada GPU untuk accelerasi.

---

## 3. Layout booting dan penyimpanan

| Device / mount | Ukuran | Isi | Keterangan |
|---|---|---|---|
| `/dev/sda1` | 300 MB vfat | EFI System Partition | `/boot/efi` |
| `/dev/sda2` | ~117 GB ext4 | OS, `/root`, `/home`, `/DATA`, `/var` | 54 GB dipakai saat dokumen dibuat |
| `/dev/nvme0n1p1` | ~469 GB ext4 | `/mnt/Storage1` | Media, data Minecraft, backup manual; 269 GB dipakai |
| `/swapfile` | ~511 MB | Swap | Terlihat di `swapon`/fstab |
| `/tmp` | tmpfs | File sementara | RAM-backed, `noatime`, mode 1777 |

`/mnt/Storage1` **tidak dicantumkan di `/etc/fstab`**. Mount berjalan, tetapi tidak ada entri fstab — verifikasi ulang setelah reboot agar tidak sampai layanan kehilangan path media/data. Kalau perlu otomatis permanen, ambil UUID device dengan `blkid /dev/nvme0n1p1`, lalu tambahkan entri fstab dan uji reboot.

### Direktori penting

| Path | Fungsi |
|---|---|
| `/` | OS, `/etc`, `/var`, `/home`, `/root` |
| `/DATA` | Data aplikasi CasaOS: `AppData` (config/volume aplikasi), `Documents`, `Downloads`, `Gallery`, `Media`, `Storage1` |
| `/DATA/AppData` | Konfigura/container data layanan (Home Assistant, Jellyfin, ESPHome, dll.) |
| `/DATA/Media` | Path media ringan/map yang di-mount ke Jellyfin sebagai `/Media` |
| `/DATA/Storage1/immich` | Sisa data Immich (container tidak aktif) |
| `/mnt/Storage1` | Disk NVMe: `Jellyfin` (library), `crafty`, `minecraft-data`, `deteksi_mobil`, `Backup` |
| `/var/lib/containerd` | Penyimpanan image/containerd (~31 GB) |
| `/var/lib/docker` | Data Docker (~1 GB) — kecil karena image store di containerd |
| `/var/log` | Log sistem/journal (journal di `/var/log/journal`) |

Perhatikan: `/DATA` ada di disk OS, sedangkan media besar ada di NVMe. Kalau disk OS penuh, bukan karena media — cek `/var/lib/containerd`, `/DATA/AppData`, dan log.

---

## 4. Stack perangkat lunak

| Lapisan | Komponen | Peran |
|---|---|---|
| OS | KDE neon Testing 24.04, kernel 7.0.0-38 | Desktop + server; Ubuntu noble base |
| Init/service | systemd, systemd-resolved, timesyncd, logind | Layanan, jaringan, waktu, login |
| Jaringan | NetworkManager, wpa_supplicant, dnsmasq/avahi | LAN, mDNS, resolusi |
| Virtualisasi | Docker + containerd (image store), overlayfs | Container aplikasi |
| Managemen | CasaOS native (`/usr/bin/casaos`) | Gateway :80, managemen app/service |
| VPN | Tailscale (container + tailscaled) | Mesh VPN, akses remote |
| Remote desktop | RustDesk | Akses desktop dari luar |
| Tunnel | cloudflared | Service ada, tunnel belum siap |
| Web/DB lama | nginx, MySQL | Diperahukan; tidak dipakai lagi |

CasaOS berjalan sebagai service native (`casaos.service`, `casaos-gateway`, `casaos-user-service`, `casaos-app-management`, `casaos-local-storage`, `casaos-message-bus`), bukan sebagai container. Ini penting: managemen aplikasi CasaOS tidak bergantung pada Docker container `casaos`.

---

## 5. Alur data

### Jellyfin
- Container `jellyfin` men-mount:
  - `/mnt/Storage1/Jellyfin/Anime` → `/Anime`
  - `/mnt/Storage1/Jellyfin/AnimeMovie` → `/AnimeMovie`
  - `/mnt/Storage1/Jellyfin/Movie` → `/Filmbrt`
  - `/DATA/Media` → `/Media`
  - `/DATA/AppData/jellyfin/config` → `/config`
- Library film/anime berada di NVMe; config/cache di `/DATA` (disk OS). Transcoding tanpa GPU gunakan CPU.

### Home Assistant
- Container `homeassistant` (host network) memasang `/DATA/AppData/homeassistant/config` → `/config`.
- Terhubung ke ESPHome (:6052) dan layanan lokal. Deteksi "mobil hitam" ada sebagai service `deteksi-mobil.service`.
- Data HA (database recorder, history) ada di config volume — ikut dalam cadangan `/DATA/AppData`.

### Crafty / Minecraft
- Container `big-bear-crafty` memakai data di `/mnt/Storage1/crafty` dan `/mnt/Storage1/minecraft-data` (periksa `docker inspect` untuk mount persis).
- Port game UDP 19132 dan rentang 25500-25600 dipakai; UI 8124/8443.
- Data world/server berada di NVMe, bukan di `/DATA`.

### ESPHome
- Container `esphome` memakai config volume dan host network; layanan di `:6052`.
- Home Assistant memanfaatkan ESPHome untuk integrasi perangkat.

### Docker/containerd
- Image disimpan di containerd (`/var/lib/containerd`), bukan di `/var/lib/docker`.
- Container dan config volumes diatur CasaOS/manual; container berhenti tidak otomatis menghapus data volume.

---

## 6. Catatan boot dan ketahanan

- OS dari `/dev/sda2`; data utama di NVMe terpisah.
- `/mnt/Storage1` tanpa entri fstab — risiko utama: setelah reboot, path `/mnt/Storage1` mungkin kosong/tidak ter-mount, sehingga Jellyfin/Crafty melihat path kosong. Cek dengan `findmnt /mnt/Storage1` setelah reboot.
- `/tmp` adalah tmpfs (RAM); file besar jangan ditulis ke `/tmp`.
- Swap kecil (~511 MB) dengan 7,6 GB RAM; beban berat bisa memicu OOM. Monitoring `free -h` dan `docker stats`.
- KDE neon adalah **Testing**, jadi update kernel/paket bisa lebih berisiko dibanding stable. Baca changelog sebelum major upgrade.
