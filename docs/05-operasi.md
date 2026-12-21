# 05 — Operasi & Perawatan

## 1. Memantau kondisi

```bash
df -h /
df -h /mnt/Storage1
free -h
docker system df
docker stats --no-stream
systemctl list-units --state=running --no-pager | head -40
```

Fokus:

- **Disk OS (`/`)**: `/var/lib/containerd` (image), `/DATA/AppData`, log/journal, `/var/lib/docker`.
- **NVMe (`/mnt/Storage1`)**: library Jellyfin, `crafty`, `minecraft-data`, `Backup`.
- **RAM**: 7,6 GB; tanpa GPU. Banyak container + transoding/LLM bisa memakan RAM; swap kecil.
- **CPU**: i5-6500T; transoding/video dan LLM CPU akan lambat.

Script cepat:

```bash
./scripts/health.sh
```

Script ini read-only (tidak mengubah konfigurasi) dan hanya memeriksa disk, container, layanan CasaOS, serta beberapa port. Kalau user belum masuk grup `docker`, `docker` akan muncul sebagai peringatan; jalankan dengan `sudo` atau tambah grup setelah logout/login.

---

## 2. Jadwal perawatan yang disarankan

| Frekuensi | Tindakan |
|---|---|
| Harian (opsional) | Cek `df -h`, `docker ps`, dan alert disk |
| Mingguan | Cek log error, `docker system df`, update keamanan jika ada |
| Bulanan | Update paket/image, uji cadangan (restore test), periksa SMART |
| Saat major change | Baca release notes, cadangan dulu, uji di jalur aman |

Periksa disk SMART:

```bash
sudo smartctl -a /dev/sda
sudo smartctl -a /dev/nvme0n1
```

---

## 3. Update

### Paket sistem

```bash
sudo apt update
sudo apt list --upgradable
sudo apt upgrade
```

- KDE neon adalah **Testing**; update besar bisa membawa kernel/paket baru. Baca changelog dan buat cadangan konfigurasi penting sebelum upgrade.
- `fwupd` untuk firmware, `neon-apt-clean.timer` untuk membersihkan cache apt secara berkala.
- Setelah reboot, cek `findmnt /mnt/Storage1` (bukan entri fstab) dan status container.

### Docker/image

```bash
docker pull <image>
docker update --restart unless-stopped <container>  # jika perlu
docker restart <container>
```

- Update image container manual/CasaOS; jangan `docker pull` lalu lupa restart.
- Home Assistant/Jellyfin/Crafty punya migrasi data internal; baca release notes dan buat cadangan sebelum versi major.
- Image lama bisa dihapus setelah stabil (`docker image prune` / hapus tag khusus), tapi jangan hapus image yang dipakai container berjalan.

### CasaOS

Gunakan tampilan/managemen CasaOS untuk update aplikasi yang diatrollanya; untuk container manual, ikuti prosedur gambar. Jangan campur update otomatis dan manual tanpa catatan.

---

## 4. Log dan diagnosa

```bash
journalctl --disk-usage
journalctl -p err -b --no-pager | tail -100
journalctl -u <service> --since "1 hour ago" --no-pager
docker logs --tail 200 <container>
docker inspect <container> --format '{{.State.Status}} {{.State.ExitCode}} {{.State.OOMKilled}}'
```

Vacuum journal bila perlu (batas aman, bukan nol):

```bash
sudo journalctl --vacuum-size=500M
```

Membersihkan cache apt:

```bash
sudo apt clean
```

Hindari `--vacuum-time=1s`/penghapusan journal seluruhnya jika masih perlu diagnosa masa lalu.

---

## 5. Ruang disk: urutan cek

Kalau disk penuh:

1. `df -h /` dan `df -h /mnt/Storage1`.
2. `sudo du -xh --max-depth=1 /var /DATA /mnt/Storage1 2>/dev/null | sort -h | tail -20`
3. Docker: `docker system df`, `du -sh /var/lib/containerd`.
4. Log: `journalctl --disk-usage`, `/var/log`.
5. Cache: `~/.cache`, `apt clean`, npm/pip cache (bila ada).
6. Data aplikasi: `/DATA/AppData` (config biasanya kecil; bisa ada database/cache besar).

Prune yang aman lebih dulu: journal vacuum, apt clean, dangling image. Volume prune dan `system prune --volumes` hanya setelah memetakan data.

Catatan riwayat: pada 21 Desember 2026 disk turun dari 84% → 49% setelah pembersihan journal/cache/image dan penghapusan backup manual. Jangan menganggap kondisi ini permanen; pantau ulang.

---

## 6. Boot dan persistensi

- `/mnt/Storage1` tidak ada entri fstab. Setelah reboot, jalankan:

```bash
findmnt /mnt/Storage1
docker ps
```

Kalau tidak ter-mount, jangan asumsikan media kosong/aman; cek mount unit/manual mount lalu perbaiki fstab dengan UUID (`blkid /dev/nvme0n1p1`), uji reboot.
- Service penting: `casaos`, `homeassistant`, `jellyfin`, `big-bear-crafty` (Docker restart policy), `tailscaled`, `ssh`.
- Container dengan restart policy `unless-stopped` akan naik saat Docker/boot mulai, kecuali secara eksplisit di-stop.

Cek:

```bash
systemctl is-enabled casaos ssh
docker inspect -f '{{.Name}} {{.HostConfig.RestartPolicy.Name}}' $(docker ps -q)
```

---

## 7. Performa dan batasan

- Tidak ada GPU: transoding Jellyfin, LLM/Ollama, whisper, TTS semuanya CPU. Hindari beban bersamaan.
- RAM 7,6 GB; perhatikan OOM di `dmesg`/`journalctl -k` dan `docker inspect` (`OOMKilled`).
- Swap ~511 MB kecil; jika sering swap, turunkan beban atau tambah swap/RAM.
- i5-6500T 4 core; jangan jalankan banyak transcode/LLM sekaligus.
- `/tmp` tmpfs: file besar di `/tmp` memakan RAM.

---

## 8. Perintah aman vs berisiko

Aman/read-only: `df`, `free`, `docker ps/logs/inspect`, `systemctl status`, `journalctl`, `ss`, `findmnt`.

Perlu kehati-hatian: `docker restart`, `docker pull` + restart, `apt upgrade` besar, `journalctl --vacuum`, `docker image/container/volume prune`.

Destruktif: `docker system prune --volumes`, `rm -rf` data, purge layanan, perubahan firewall. Selalu catat apa yang dihapus dan pastikan cadangan bila data penting.
