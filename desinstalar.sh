#!/usr/bin/env bash
# ==============================================================================
# Desinstalador — Adaptador USB 3.0 -> VGA Knup KP-AD006 (FL2000)
# ==============================================================================
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "ERRO: Execute este script como root:" >&2
    echo "  sudo $0" >&2
    exit 1
fi

echo "=== Desvinculando dispositivo USB e descarregando módulo fl2000 ==="
for intf in /sys/bus/usb/drivers/fl2000/[0-9]*:1.0; do
    [[ -e "$intf" ]] && basename "$intf" > /sys/bus/usb/drivers/fl2000/unbind 2>/dev/null || true
done
sleep 1
modprobe -r fl2000 2>/dev/null || true

echo "=== Removendo módulo do DKMS ==="
if command -v dkms >/dev/null 2>&1; then
    dkms remove -m fl2000 -v 0.0.1 --all 2>/dev/null || true
fi

rm -rf /usr/src/fl2000-0.0.1
rm -f /etc/modprobe.d/fl2000-storage.conf
depmod -a

echo "Driver fl2000 removido completamente do sistema."
