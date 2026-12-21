#!/usr/bin/env bash
# health.sh — cek read-only kondisi server homelab.
# Tidak mengubah konfigurasi. Jalankan: ./scripts/health.sh
set -u

warn=0
ok() { printf '  [ OK ] %s\n' "$1"; }
info() { printf '  [info] %s\n' "$1"; }
warning() { printf '  [WARN] %s\n' "$1"; warn=1; }

echo "== Disk =="
df -h / /mnt/Storage1 2>/dev/null || df -h /

echo
echo "== Mount data =="
if findmnt -r /mnt/Storage1 >/dev/null 2>&1; then
  ok "/mnt/Storage1 ter-mount"
else
  warning "/mnt/Storage1 tidak ter-mount (perlu dicek setelah reboot)"
fi

echo
echo "== Layanan sistem =="
for svc in casaos casaos-gateway ssh; do
  if systemctl is-active --quiet "$svc" 2>/dev/null; then
    ok "$svc aktif"
  else
    warn "$svc tidak aktif"
  fi
done

echo
echo "== Docker =="
if command -v docker >/dev/null 2>&1; then
  if docker info >/dev/null 2>&1; then
    running=$(docker ps --format '{{.Names}}' | wc -l)
    total=$(docker ps -a --format '{{.Names}}' | wc -l)
    info "container running: $running / total: $total"
    docker ps --format '  {{.Names}}\t{{.Status}}'
  else
    warning "Docker belum bisa diakses (sudo/group docker?)"
  fi
else
  warning "docker tidak terpasang/terlihat"
fi

echo
echo "== Port utama =="
for p in 80 8123 8097 8124 6052; do
  if ss -tln 2>/dev/null | grep -q ":$p "; then
    ok "port $p listen"
  else
    info "port $p tidak listen"
  fi
done

echo
echo "== RAM =="
free -h

echo
if [ "$warn" -eq 0 ]; then
  echo
  echo "Ringkas: tidak ada peringatan cepat."
  exit 0
else
  echo
  echo "Ringkas: ada peringatan; periksa bagian terkait."
  exit 1
fi
