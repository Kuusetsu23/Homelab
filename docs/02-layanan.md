# 02 — Layanan

Daftar layanan yang berjalan (atau pernah berjalan) pada server, plus cara memeriksa/mengatur. Port ditampilkan yang dipublikasikan Docker/host; `0.0.0.0` berarti terbuka ke semua interface (lihat juga `04-jaringan-keamanan.md`).

## 0. Cek cepat kondisi

```bash
docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}'
ss -tlnp | grep -E ':80 |:8123|:8097|:8124|:6052'
systemctl status casaos homeassistant --no-pager 2>/dev/null
findmnt /mnt/Storage1
```

---

## 1. CasaOS

| Item | Keterangan |
|---|---|
| Peran | Layanan managemen server dan pintu aplikasi |
| Jenis | Native (bukan container): `/usr/bin/casaos` |
| Alamat | `http://localhost/` (port 80, `casaos-gateway`) |
| Layanan terkait | `casaos`, `casaos-gateway`, `casaos-user-service`, `casaos-app-management`, `casaos-local-storage`, `casaos-message-bus` |
| Data | `/DATA/AppData`, `/DATA/Documents`, `/DATA/Downloads`, `/DATA/Gallery`, `/DATA/Media` |

CasaOS menjadi pengelola aplikasi/container dan gateway HTTP. Port 80 dipegang `casaos-gateway`, bukan nginx.

Cek/restart:

```bash
systemctl status casaos casaos-gateway --no-pager
sudo systemctl restart casaos casaos-gateway
```

Catatan: CasaOS adalah Testing/lokal; versi eksplisit tidak dicantumkan karena build bisa berubah. Gunakan tampilan CasaOS untuk informasi versi yang lebih tepat.

---

## 2. Home Assistant

| Item | Keterangan |
|---|---|
| Fungsi | Home automation, integrasi perangkat, log/rekam |
| Container | `homeassistant`, image `homeassistant/home-assistant:2026.12.1` |
| Port | `:8123` (HTTP) |
| Network | host network |
| Data | `/DATA/AppData/homeassistant/config` → `/config` |
| Lain | `/run/dbus` dan `/etc/localtime` di-mount; service `deteksi-mobil.service` ("Deteksi Mobil Hitam") ada di host |

Alamat: `http://localhost:8123`.

Cek/log:

```bash
docker logs --tail 100 homeassistant
docker restart homeassistant
```

Catatan: karena host network, HA melihat semua interface/port lokal. Integrasi ESPHome dan perangkat lokal bergantung pada network ini. Database recorder internal ada di folder config — ikut saat membackup `/DATA/AppData`.

---

## 3. Jellyfin

| Item | Keterangan |
|---|---|
| Fungsi | Media server (film, anime, TV, musik) |
| Container | `jellyfin`, image `linuxserver/jellyfin:12.2ubu2604-ls53` |
| Port publik | `8097`→`8096` (HTTP), `8921`→`8920` (HTTPS), `1901`→`1900` (DLNA), `7359` (discovery) |
| Data library | `/mnt/Storage1/Jellyfin/Anime`→`/Anime`, `AnimeMovie`→`/AnimeMovie`, `Movie`→`/Filmbrt` |
| Data media lain | `/DATA/Media`→`/Media` |
| Config/cache | `/DATA/AppData/jellyfin/config`→`/config`; cache volume terpisah |
| Transcoding | Tidak ada GPU; bergantung CPU |

Alamat: `http://localhost:8097` (HTTPS opsional `:8921`).

Cek:

```bash
docker logs --tail 100 jellyfin
docker restart jellyfin
findmnt /mnt/Storage1
```

Catatan: library berada di NVMe. Kalau `/mnt/Storage1` tidak ter-mount, Jellyfin tetap hidup tapi path library kosong. Transcoding 4K/bebrapa pada i5-6500T bisa berat; prioritas direct play.

---

## 4. Crafty (Minecraft / game server manager)

| Item | Keterangan |
|---|---|
| Fungsi | Manajemen server game (Crafty Controller) |
| Container | `big-bear-crafty`, image `registry.gitlab.com/crafty-controller/crafty-4:4.10.4` |
| Port UI | `8124` (HTTP), `8443` (HTTPS) |
| Port game | UDP `19132`; rentang TCP `25500-25600` di-publish |
| Internal | `8000`, `8123` (tidak dipublish ke host) |
| Data | `/mnt/Storage1/crafty` dan `/mnt/Storage1/minecraft-data` (verifikasi `docker inspect`) |

Alamat: `http://localhost:8124` atau `https://localhost:8443`.

Cek:

```bash
docker logs --tail 100 big-bear-crafty
docker port big-bear-crafty
```

Penting: rentang `25500-25600` adalah port game/backup Crafty yang terekspos ke semua interface. Ini luas dan berisiko jika tidak diperlukan — lihat `04-jaringan-keamanan.md`. Untuk server game, pastikan hanya port yang benar-benar dipakai dibuka, dan akses admin membatasi ke LAN/VPN.

---

## 5. ESPHome

| Item | Keterangan |
|---|---|
| Fungsi | Kompilasi firmware/kontrol perangkat ESPHome |
| Container | `esphome`, image `ghcr.io/esphome/esphome:2026.5.1` |
| Port | `:6052` (host network) |
| Data | config volume ESPHome |
| Integrasi | Dipakai Home Assistant |

Alamat: `http://localhost:6052`.

Cek:

```bash
docker logs --tail 100 esphome
docker inspect -f '{{.HostConfig.NetworkMode}}' esphome
```

Catatan: host network memungkinkan ESPHome melihat perangkat lokal langsung.

---

## 6. Tailscale

| Item | Keterangan |
|---|---|
| Fungsi | VPN mesh / akses remote aman |
| Container | `tailscale`, image `tailscale/tailscale:v1.98.3` |
| Host | `tailscaled` juga berjalan di host |
| IP | `localhost` (alamat Tailscale disamarkan) (`tailscale0`) |

Gunakan Tailscale untuk akses SSH/HTTP ke server dari luar, bukan membuka port ke publik. Pastikan node sudah login dan key expiry sesuai kebijakan organisasi/akun.

Cek:

```bash
tailscale status
tailscale ip -4
docker ps --filter name=tailscale
```

Catatan: ada dua lapis (container dan host tailscaled); hindari konfigurasi yang tumpang tindih tanpa sengaja. Kalau hanya perlu akses, satu lapis biasanya cukup.

---

## 7. SSH, Samba, CUPS

| Layanan | Port | Keterangan |
|---|---|---|
| OpenSSH | 22 | Akses shell; root login key-only, password authentication **aktif** |
| Samba (smbd/nmbd) | 139, 445 | Berbagi file Windows/Linux |
| CUPS | 631 | Penjadwal printer |

Cek:

```bash
systemctl status ssh smbd cups --no-pager
ss -tlnp | grep -E ':22 |:445 |:631 '
```

SSH password auth aktif — disarankan dipindah ke key-only dan password auth dimatikan setelah kunci terpasang (lihat `04-jaringan-keamanan.md`).

---

## 8. RustDesk dan Cloudflare Tunnel

### RustDesk
- Service `rustdesk` berjalan (server + klien), port berjalan dinamis.
- Cocok untuk remote desktop desktop, tetapi port dan ID harus diperlakukan sebagai akses tidak aman jika terbuka ke publik. Batasi ke LAN/VPN bila tidak perlu.

### Cloudflare Tunnel (`cloudflared`)
- Service dan timer (`cloudflared-update.timer`) ada, tetapi tunnel **belum siap**: konfigurasi tidak menemukan origin certificate (`cert.pem`), sehingga tidak ada route publish yang valid.
- Artinya: layanan berjalan, tetapi **tidak** mengpublikasikan situs apa pun ke internet.
- Jika ingin memakai Cloudflare Tunnel, konfigurasi origin cert/route dengan benar; jika tidak perlu, matikan service/timer untuk mengurangi kompleksitas.

Cek:

```bash
systemctl status cloudflared --no-pager
journalctl -u cloudflared --tail -50
sudo cloudflared tunnel list 2>&1 | head
```

---

## 9. Container berhenti (tidak aktif)

Container berikut masih ada (image/data tersimpan) tetapi sedang berhenti:

| Container | Image | Catatan |
|---|---|---|
| `big-bear-ollama-cpu` | `ollama/ollama:0.40.13` | LLM CPU; tanpa GPU, lambat |
| `big-bear-faster-whisper` | `linuxserver/faster-whisper:3.8.1` | Transkripsi speech (CPU) |
| `kokoro-tts` | `ghcr.io/remsky/kokoro-fastapi-cpu:latest` | Text-to-speech CPU |
| `adguard-home` | `adguard/adguardhome:v0.107.79` | DNS/adblock; tidak aktif |

Mereka tidak memakai port publik saat mati. Data/volume tetap ada; kalau perlu, nyalakan dengan `docker start <nama>` (pastikan konfigurasi/port sesuai). Jangan menyalakan semuanya sekaligus karena RAM hanya 7,6 GB dan tidak ada GPU.

Sisa data Immich: `/DATA/Storage1/immich` ada, tetapi container Immich tidak berjalan (kemungkinan lama/diubah rencana). Periksa sebelum menghapus.

---

## 10. Layanan yang dihapus/diubah (ringkas)

| Layanan | Aksi | Konsekuensi |
|---|---|---|
| nginx (web server Laravel) | Diperahukan paket, site dihapus | Port `8080` tidak listen; aplikasi laundry berhenti |
| MySQL (server sistem) | Diperahukan, datadir dibersihkan | Port `3306` tidak listen; DB `laundry` di-drop |
| Aplikasi Laravel laundry | Dinonaktifkan, DB di-drop | Kode di `/var/www/laravel/...` mungkin masih ada, tapi tidak di-host |
| PHP-FPM | Masih aktif (tidak dipakai) | Bisa dimatikan/diperahukan bila tidak ada site lain |

`php8.3-fpm` masih berjalan meski tidak ada site nginx. Kalau tidak butuh PHP, matikan/di-perahukan terpisah.

---

## 11. Aplikasi desktop (bukan layanan server)

- **Hermes desktop** — aplikasi agen AI lokal (port gateway lokal).
- **VacuumTube** — pemutar media Electron.
- **VLC** — pemutar media.
- **KDE Connect** — integrasi perangkat KDE.
- **RustDesk** — klien/server remote desktop (lihat atas).

Ini milik sesi desktop, bukan bagian dari stack media/server; dokumen ini tidak menjelaskan konfigurasi akun/aplikasi keduanya.
