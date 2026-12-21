# 03 — Docker & CasaOS

## 1. Arsitektur penyimpanan Docker

Server memakai **containerd image store**, bukan penyimpanan klasik `/var/lib/docker` saja:

| Lokasi | Peran | Ukuran perkiraan |
|---|---|---|
| `/var/lib/containerd` | Image, layer, metadata containerd | ~31 GB |
| `/var/lib/docker` | Data Docker (overlay/state) | ~1 GB |
| `/var/lib/docker/volumes` / volume named | Data volume aplikasi | sebagian di `/DATA/AppData`, sebagian anonim |

Konsekuensi praktis: `du -sh /var/lib/docker` bisa tampak kecil padahal image besar. Untuk pemantauan ruang disk, gunakan `docker system df` dan `/var/lib/containerd`, bukan hanya `/var/lib/docker`.

Storage driver: `overlayfs`. Root filesystem ext4.

Cek:

```bash
docker info | grep -E 'Storage Driver|Docker Root Dir|Containerd'
docker system df
docker system df -v
du -sh /var/lib/containerd /var/lib/docker
```

---

## 2. Inventaris container (9 total)

| Container | Image | Status | Port publik | Data |
|---|---|---|---|---|
| `homeassistant` | `homeassistant/home-assistant:2026.12.1` | Up | 8123 | `/DATA/AppData/homeassistant/config` |
| `big-bear-crafty` | `crafty-4:4.10.4` | Up | 8124, 8443, UDP 19132, 25500-25600 | `/mnt/Storage1/crafty`, `minecraft-data` |
| `esphome` | `esphome:2026.5.1` | Up (healthy) | 6052 (host network) | config volume ESPHome |
| `jellyfin` | `linuxserver/jellyfin:12.2ubu2604-ls53` | Up | 8097, 8921, 1901, 7359 | `/mnt/Storage1/Jellyfin`, `/DATA/Media`, config |
| `tailscale` | `tailscale:v1.98.3` | Up | — | state Tailscale |
| `big-bear-ollama-cpu` | `ollama:0.40.13` | Exited | — | volume model/config |
| `big-bear-faster-whisper` | `faster-whisper:3.8.1` | Exited | — | config/data |
| `kokoro-tts` | `kokoro-fastapi-cpu:latest` | Exited | — | config/data |
| `adguard-home` | `adguardhome:v0.107.79` | Exited | — | config/work |

Catatan: status diambil saat dokumentasi dibuat; container boleh berubah. Ada 26 volume named (termasuk anonim), dan beberapa data aplikasi berada di bind mount (`/DATA/...`, `/mnt/Storage1/...`), bukan di volume Docker.

Periksa detail:

```bash
docker inspect homeassistant --format '{{json .Mounts}}'
docker inspect big-bear-crafty --format '{{json .Mounts}}'
docker inspect -f '{{.HostConfig.RestartPolicy.Name}}' homeassistant jellyfin
docker port big-bear-crafty
```

Restart policy umumnya `unless-stopped` (sesuai skrip recreate lama), tetapi verifikasi per container — jangan mengasumsikan.

---

## 3. CasaOS

CasaOS bukan container; service native:

- `casaos` — main service (`/usr/bin/casaos -c /etc/casaos/casaos.conf`)
- `casaos-gateway` — pintu HTTP port 80
- `casaos-user-service`, `casaos-app-management`, `casaos-local-storage`, `casaos-message-bus`

Data aplikasi umumnya di `/DATA/AppData/<nama-app>`. CasaOS juga memakai `/DATA` untuk dokument/download/gallery.

`/etc/casaos/` berisi konfigurasi (`casaos.conf`, `gateway.ini`, `app-management.conf`, `local-storage.conf`). Jangan commit file ini utuh ke publik jika ada nilai sensitif; untuk dokumentasi, cukup paparkan strukturnya.

Ada `/home/kuu/recreate.sh` yang berisi perintah `docker run` untuk sejumlah container (termasuk Immich/piper yang tidak sedang berjalan). Skrip itu **berisi kredensial lama** dan tidak untuk dipublikasikan. Gunakan sebagai referensi konsep, bukan salinan langsung.

---

## 4. Perintah harian yang aman

```bash
docker ps -a
docker logs --tail 200 <container>
docker exec -it <container> sh        # jika image punya sh
docker restart <container>
docker stop <container> && docker start <container>
docker stats --no-stream
docker system df
```

Restart container bukan pengganti penanganan akar: jika container crash berulang, cek log dan `docker inspect` (exit code, OOM, konfigurasi port/mount).

---

## 5. Image dan prunes — baca dulu

- `docker image prune` (tanpa `-a`): menghapus image dangling/untagged. Relatif aman.
- `docker image prune -a`: menghapus image **tanpa container terpasang**. Image container berhenti (stopped) masih terikat dan biasanya tidak dihapus; image yang hanya dipakai container berjalan aman.
- `docker container prune`: menghapus container berhenti. **Data volume tidak otomatis terhapus**, tapi config container/port mapping hilang. Gunakan jika tidak butuh container lama.
- `docker volume prune`: menghapus volume yang tidak dipakai container apa pun. Berisiko menghapus data aplikasi yang volume-nya terikat container berhenti. Jangan dijalani tanpa daftar volume dulu.
- `docker system prune -a --volumes`: paling agresif; hapus image tak dipakai + container berhenti + volume tak dipakai. Hindari di server produksi/homelab tanpa cadangan.

Disk image/containerd bisa jauh lebih besar dari `/var/lib/docker`. Untuk membersihkan image, lihat dulu `docker system df -v` dan peta image ke container.

---

## 6. Logging

- Docker log default JSON di `/var/lib/docker/containers/<id>/<id>-json.log` (bisa tumbuh besar).
- Sistem: journald (`journalctl`), plus `/var/log`.
- Batasi ukuran log Docker jika perlu (`/etc/docker/daemon.json` → `log-opts` max-size/max-file), lalu restart Docker (berdampak pada container). Catatan: mengganti konfigurasi log butuh restart Docker; rencanakan jeda.

Cek:

```bash
docker logs --tail 100 <container>
journalctl -u docker --tail -100
du -sh /var/lib/docker/containers 2>/dev/null
```

---

## 7. Jaringan container

- `homeassistant`, `esphome`: host network (melihat semua interface/port lokal).
- `jellyfin`, `big-bear-crafty`, `tailscale`: bridge/publikasi port sesuai `docker port`.
- Beberapa bridge Docker lokal (beberapa linkdown).
- Port yang dipublish `0.0.0.0` tersedia di semua interface; lihat `04` untuk implikasi keamanan.

Cek:

```bash
docker network ls
docker inspect -f '{{json .NetworkSettings.Ports}}' jellyfin
ip -brief addr | grep docker
```

---

## 8. Catatan ruang disk

- `/var/lib/containerd` besar karena image; `/DATA` di disk OS; media besar di NVMe.
- Kalau disk OS penuh, cek urutan: `/var/log` & journal, `/var/lib/containerd`, `/DATA/AppData`, `/var/lib/docker`, cache apt/user.
- Kalau disk NVMe penuh, cek `/mnt/Storage1/Jellyfin` (library), `Backup`, `crafty`, `deteksi_mobil`.
- Jangan hapus volume/image untuk "bebas ruang" tanpa memetakan pemakaiannya; lihat `06` untuk strategi cadangan.
