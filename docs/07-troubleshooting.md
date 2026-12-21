# 07 — Troubleshooting

Prinsip: amati → batasi → tindakan → catat. Jangan langsung `prune`/hapus saat suspek disk; ketahui dulu apa yang memakai ruang.

## 1. Layanan tidak merespon

```bash
docker ps -a --filter name=<container>
docker logs --tail 200 <container>
docker inspect <container> --format '{{.State.Status}} {{.State.ExitCode}} {{.HostConfig.RestartPolicy.Name}}'
ss -tlnp | grep ':<port> '
curl -sv --max-time 5 http://127.0.0.1:<port>/ 2>&1 | head -40
```

- Container `Exited`: cek exit code/OOM (`.State.OOMKilled`), log, mount/port.
- Container `Up` tapi port tidak listen: cek binding host/network, service internal, firewall (bila ada), dan apakah port benar-benar dipakai aplikasi.
- Host network (HA/ESPHome): pastikan tidak ada proses lain memakai port; cek `ss`.
- Coba restart container, lalu layanan sistem terpasang (`systemctl status casaos`) bila terkait CasaOS.

## 2. Disk penuh

```bash
df -h
sudo du -xh --max-depth=1 /var /DATA /mnt/Storage1 2>/dev/null | sort -h | tail -20
docker system df
journalctl --disk-usage
```

- Jika `/` penuh: cek `/var/lib/containerd`, `/DATA/AppData`, journal/log, cache. Vacuum journal, apt clean, dangling image lebih dulu.
- Jika `/mnt/Storage1` penuh: library Jellyfin, `crafty`, `Backup`, `deteksi_mobil`.
- Jangan hapus volume/container tanpa memetakan pemakaian; lihat `03` dan `06`.

## 3. Setelah reboot: path media kosong

```bash
findmnt /mnt/Storage1
docker ps
docker logs --tail 100 jellyfin
```

`/mnt/Storage1` tanpa entri fstab. Kalau tidak ter-mount, Jellyfin/Crafty bisa melihat path kosong. Perbaiki mount (fstab UUID/unit), uji reboot, lalu verifikasi library/server muncul. Jangananggap data hilang hanya karena path kosong.

## 4. Home Assistant tidak buka / error

```bash
docker ps --filter name=homeassistant
docker logs --tail 200 homeassistant
curl -I http://127.0.0.1:8123/
```

- Cek mount config (`/DATA/AppData/homeassistant/config`) dan izin.
- Kalau ada migrasi DB/version, baca log; jangan rollback sembarangan tanpa cadangan.
- Host network: pastikan port 8123 tidak dipakai proses lain.
- Jika HA restart loop, cek OOM (`dmesg | grep -i oom`) dan pemakaian RAM.

## 5. Jellyfin tidak menemukan media

```bash
findmnt /mnt/Storage1
docker inspect jellyfin --format '{{json .Mounts}}'
docker logs --tail 100 jellyfin | grep -iE 'error|missing|library'
```

- Pastikan `/mnt/Storage1` ter-mount dan path `Jellyfin/{Anime,AnimeMovie,Movie}` ada.
- Cek izin user container terhadap file (UID/GID); library di NVMe bisa permission issue.
- Kalau path berubah, perbarui library di Jellyfin; jangan asumsikan file hilang hanya karena scan gagal.
- Transcoding lambat/error: cek log transcode dan beban CPU; coba direct play.

## 6. Crafty / Minecraft

```bash
docker ps --filter name=crafty
docker port big-bear-crafty
docker logs --tail 200 big-bear-crafty
```

- UI 8124/8443; game UDP 19132; rentang 25500-25600. Kalau port dipakai proses lain, Docker gagal bind.
- Data di `/mnt/Storage1/crafty`/`minecraft-data`; cek izin dan bahwa disk ter-mount.
- Rentang port luas: pastikan tidak konflik dan tidak perlu dibuka publik.
- Kalau server game berjalan tapi tidak bisa dijoin: cek firewall/router, versi protokol, dan port game yang benar (bukan UI).

## 7. ESPHome / Home Assistant tidak saling terhubung

```bash
docker inspect -f '{{.HostConfig.NetworkMode}}' esphome
ss -tlnp | grep ':6052 '
docker logs --tail 100 esphome
```

- ESPHome pakai host network; HA harus bisa menjangkau perangkat/port ESPHome.
- Cek token/URL koneksi di konfigurasi (jangan publikasi), dan apakah perangkat benar berada di LAN yang sama.
- Jika ESPHome restart/compile gagal, cek log kompilasi dan sumber daya.

## 8. Tailscale

```bash
tailscale status
tailscale ip -4
docker ps --filter name=tailscale
```

- Node offline/ key expiry: login/renew di akun Tailscale; cek ACL.
- Ada tailscaled host dan container; hindari konfigurasi tumpang tindih. Untuk akses, pastikan node berada di network yang sama.
- Alamat Tailscale bisa berubah jika node reinstall; dokumentasikan IP terkini.

## 9. Docker/containerd penuh atau image tidak muncul

```bash
docker system df -v
du -sh /var/lib/containerd /var/lib/docker
docker image ls
```

- Image store di containerd; `/var/lib/docker` kecil bukan indikasi aman.
- Hapus image dangling dulu; `-a` hanya image tanpa container; volume prune berisiko.
- Kalau containerd penuh, prioritaskan pemulihan cadangan/data sebelum menghapus image yang mungkin dibutuhkan.

## 10. SSH / akses tertutup

```bash
systemctl status ssh --no-pager
sudo sshd -T | grep -E 'port|passwordauthentication|permitrootlogin'
ss -tlnp | grep ':22 '
```

- Pastikan kunci SSH sudah terpasang sebelum mematikan password auth.
- Jika terkunci, gunakan konsol/rescue; jangan ubah multiple pengaturan sekaligus.
- Port/alias di client berbeda; cek `ssh -v`.

## 11. Samba/CUPS

```bash
systemctl status smbd cups --no-pager
ss -tlnp | grep -E ':445 |:631 '
```

- Cek share/izin printer; layanan desktop bisa berhenti jika session tidak ada.
- Untuk server headless, pastikan service di-enable dan bukan hanya user session.

## 12. Kejadian aneh/perf penuh

- `dmesg | grep -iE 'oom|kill'`, `docker inspect` OOMKilled.
- Cek `/tmp` (tmpfs) dan RAM; jangan simpan file besar di `/tmp`.
- Periksa waktu (`timedatectl`) — kemiripan/log/error bisa akibat clock drift.

## 13. Kapan meminta bantuan / eskalasi

- Data penting terancam: hentikan penulisan, buat salinan apa adanya, jangan rebuild.
- Perubahan konfigurasi yang tidak bisa dibatalkan: catat langkah, pulihkan dari cadangan.
- Jika tanpa cadangan dan data penting: utamakan pemulihan data, bukan pembersihan disk.
