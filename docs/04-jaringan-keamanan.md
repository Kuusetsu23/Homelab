# 04 — Jaringan & Keamanan

## 1. Antarmuka dan alamat

| Interface | Alamat | Peran |
|---|---|---|
| `eno1` | `localhost` (LAN lokal) | LAN utama; gateway LAN lokal |
| `docker0` / `br-*` | bridge Docker lokal | Bridge Docker |
| `tailscale0` | `localhost` (alamat Tailscale disamarkan) | Tailscale IPv4 (mesh VPN) |
| IPv6 link-local/ULA | `fe80::...`, ULA (disamarkan) | Link-local/Tailscale IPv6 |

- Hostname: `server`; mDNS name: `server.local` (Avahi).
- Timezone: Asia/Makassar (WITA).
- IP publik: dinamis, ISP Telkom Indonesia. Tidak ada IP statis/domain yang didokumentasikan di repo. Akses luar sebaiknya via Tailscale.

Jaringan LAN dianggap jaringan yang bisa dipercaya sebagian, tetapi server ini mengekspos banyak port ke `0.0.0.0` — lihat bagian 3.

---

## 2. Port yang terdengar (ringkas)

| Port | Protokol | Layanan | Catatan |
|---|---|---|---|
| 22 | TCP | SSH | root key-only; password auth aktif |
| 80 | TCP | CasaOS gateway | `casaos-gateway` |
| 137, 138 | UDP | Samba/NMB | discovery/file sharing |
| 139, 445 | TCP | Samba | berbagi file |
| 5353 | UDP | Avahi/mDNS | `server.local` |
| 631 | TCP | CUPS | printer |
| 6052 | TCP | ESPHome | host network |
| 8123 | TCP | Home Assistant | host network |
| 8097 | TCP | Jellyfin HTTP | mapping 8097→8096 |
| 8921 | TCP | Jellyfin HTTPS | mapping 8921→8920 |
| 1901 | TCP/UDP | Jellyfin DLNA | mapping 1901→1900 |
| 7359 | TCP | Jellyfin discovery | — |
| 8124 | TCP | Crafty UI HTTP | — |
| 8443 | TCP | Crafty UI HTTPS | — |
| 19132 | UDP | Minecraft game | — |
| 25500-25600 | TCP | Crafty/game ports | rentang luas, `0.0.0.0` |
| port dinamis | TCP/UDP | RustDesk | remote desktop |
| 8080 | — | nginx (lama) | **tidak listen** |
| 3306 | — | MySQL (lama) | **tidak listen** |

Cek ulang:

```bash
ss -tlnp
ss -ulnp
docker ps --format 'table {{.Names}}\t{{.Ports}}'
```

---

## 3. Posisi eksposur (paling penting)

- **UFW status: inactive.** Tidak ada aturan firewall host yang aktif.
- Docker mempublikasikan port di `0.0.0.0`. Trafik yang diterima Docker sering **melewati chain INPUT/aturan UFW** karena dikelola iptables/nftables Docker; aturan UFW tidak selalu memblokir port yang di-publish Docker. Gunakan chain `DOCKER-USER` atau binding port ke alamat tertentu.
- Crafty mem-publish rentang `25500-25600` (101 port) plus 8124/8443/19132. Ini eksposur yang lebar. Pastikan tidak ada port forwarding router ke rentang itu kecuali memang diperlukan.
- Home Assistant/ESPHome pakai host network, sehingga semua layanan lokal mereka bisa terlihat di interface host.
- RustDesk dan Tailscale menambah jalur akses; RustDesk harus dibatasi kalau tidak perlu publik.
- Cloudflare Tunnel **tidak** aktif publish (konfigurasi tidak lengkap), jadi bukan jalur eksposur saat ini.

Unknown: kebijakan port forwarding di router ISP. Asumsikan server hanya reachable dari LAN kecuali ada konfigurasi router; verifikasi dari luar bila perlu.

---

## 4. SSH

Observasi:

- Port 22.
- `PermitRootLogin without-password` (root hanya key).
- `PasswordAuthentication yes`.

Rekomendasi:

1. Pasang kunci SSH untuk user `kuu`/akses yang dipakai, uji login kunci tanpa password.
2. Matikan password auth (`PasswordAuthentication no`) setelah kunci terverifikasi; jangan lupa akses konsol/recovery.
3. Pertimbangkan port non-standar (opsional, bukan pengganti autentikasi kuat).
4. Batasi sumber SSH ke LAN/VPN jika memungkinkan (firewall/binding).
5. Aktifkan login retry/banjir (fail2ban atau equivalent) jika diperlukan.

Contoh yang **harus** diuji dengan aman (jangan langsung reboot/restart tanpa akses cadangan):

```bash
sudo sshd -T | grep -E 'passwordauthentication|permitrootlogin'
```

Setelah mengubah `/etc/ssh/sshd_config`, validasi `sudo sshd -t`, lalu restart/reload SSH; simpan sesi SSH terbuka sebagai cadangan.

---

## 5. Firewall: mengapa hati-hati

UFW tidak aktif. Kalau diaktifkan:

1. Pastikan akses SSH tetap terbuka **sebelum** mengaktifkan (`ufw allow OpenSSH` atau port spesifik), idealnya lewat konsol/hard reseat.
2. Ingat Docker: aturan UFW tidak otomatis melindungi port yang dipublish Docker. Gunakan `DOCKER-USER` untuk membatasi trafik hasil forward, atau publikasikan ke alamat spesifik (`-p <alamat-lan>:8123:8123`) bila hanya LAN.
3. Uji dari LAN dan (jika mungkin) dari jaringan lain; jangan alihkan akses remote ke Tailscale dulu.
4. Catat aturan yang ditambahkan agar bisa direvios.

Prinsip: biasakan **bind to LAN/VPN**, bukan membuka ke `0.0.0.0`. Untuk layanan yang hanya dipakai lokal (HA, ESPHome), pertimbangkan `127.0.0.1`/LAN dan akses lewat Tailscale.

---

## 6. Akses remote

| Jalur | Status | Catatan |
|---|---|---|
| Tailscale (`localhost`) | Aktif | Disarankan untuk SSH/HTTP dari luar |
| Cloudflare Tunnel | Belum siap | Tidak ada origin cert; tidak publish |
| RustDesk | Aktif | Port dinamis; batasi jalur |
| Port forwarding router | Tidak diketahui | Hindari membuka 25500-25600/8443 secara langsung |

Tailscale lebih aman daripada port forwarding karena tidak membuka port publik. Pastikan perangkat yang masuk ke tailnet diatur (ACL/key expiry) dan tidak ada node tanpa kontrol.

---

## 7. Transport & keberlakuan TLS

- Tidak ada reverse proxy/TLS yang didokumentasikan untuk CasaOS/HA/Jellyfin.
- Port 8443 (Crafty) dan 8921 (Jellyfin) mungkin memakai sertifikat self-signed; browser akan memperingatkan.
- Hindari mengirim data sensitif melalui HTTP tanpa enkripsi di jaringan yang tidak dipercaya; gunakan Tailscale/WireGuard atau HTTPS yang valid bila perlu.
- Kalau nanti dipasang reverse proxy/TLS, dokumentasikan alamat dan sertifikat terpisah (jangan kunci privat di repo).

---

## 8. Kebersihan kredensial

- Tidak ada password/token/key di repo ini.
- File yang **tidak** boleh di-commit: `.env`, `recreate.sh` (berisi kredensial lama), kunci SSH, token Cloudflare, file konfigurasi gateway/CasaOS yang berisi nilai rahasia, backup yang mengandung data pribadi.
- Gunakan `.env.example` dan variabel lingkungan; permission file `600` untuk secret.
- Kalau ragu, cek: `git status`, `git diff --cached`, dan ganti nama file sebelum commit.
- Rotasi kredensial lama yang pernah ada di `recreate.sh`/skrip jika sempat terpapar.

---

## 9. Checklist keamanan singkat

- [ ] Uji login SSH berbasis kunci, lalu matikan password auth (bila aman).
- [ ] Pertimbangkan mengaktifkan firewall dengan aturan Docker yang benar; jangan terkunci di SSH.
- [ ] Batasi/persempit rentang Crafty `25500-25600`; pastikan tidak ada port forwarding publik.
- [ ] Batasi RustDesk ke LAN/VPN; matikan jika tidak dipakai.
- [ ] Pastikan Tailscale hanya node tepercaya; atur key expiry/ACL.
- [ ] Periksa Cloudflared: selesaikan atau matikan service/timer.
- [ ] Aktifkan cadangan otomatis (lihat `06`) dan uji restore.
- [ ] Periksa pembaruan keamanan rutin (`apt`, Docker image, CasaOS).
