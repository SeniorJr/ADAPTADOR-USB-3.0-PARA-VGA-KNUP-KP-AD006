#!/usr/bin/env bash
# ==============================================================================
# Instalador Automático (DKMS) — Adaptador USB 3.0 -> VGA Knup KP-AD006 (FL2000)
# Alvo principal: openSUSE Tumbleweed / Slowroll / Leap (Kernel 7.1+)
# ==============================================================================
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
    echo "ERRO: Execute este script como root:" >&2
    echo "  sudo $0" >&2
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DRIVER_SRC="${SCRIPT_DIR}/driver-src"
PKG_DIR="${SCRIPT_DIR}/packages"
DKMS_NAME="fl2000"
DKMS_VER="0.0.1"
DKMS_DEST="/usr/src/${DKMS_NAME}-${DKMS_VER}"
RUNNING_KVER="$(uname -r)"

echo "=== [1/5] Verificando e instalando dependências do sistema ==="
NEEDED_PKGS=()
for cmd_pkg in "gcc:gcc" "make:make" "rsync:rsync" "curl:curl" "patch:patch"; do
    cmd="${cmd_pkg%%:*}"
    pkg="${cmd_pkg##*:}"
    if ! command -v "$cmd" >/dev/null 2>&1; then
        NEEDED_PKGS+=("$pkg")
    fi
done

if ! rpm -q kernel-default-devel >/dev/null 2>&1; then
    NEEDED_PKGS+=("kernel-default-devel")
fi

if ! rpm -q dkms >/dev/null 2>&1; then
    NEEDED_PKGS+=("dkms")
fi

if [[ ${#NEEDED_PKGS[@]} -gt 0 ]]; then
    echo "Instalando pacotes ausentes via zypper: ${NEEDED_PKGS[*]}"
    if ! zypper -n install "${NEEDED_PKGS[@]}"; then
        echo "Aviso: zypper falhou (possivelmente offline). Tentando instalar RPM local do DKMS..."
        if ! rpm -q dkms >/dev/null 2>&1 && compgen -G "${PKG_DIR}/dkms-*.noarch.rpm" >/dev/null; then
            rpm -Uvh "${PKG_DIR}"/dkms-*.noarch.rpm
        fi
    fi
else
    echo "Todas as dependências (gcc, make, rsync, kernel-default-devel, dkms) já estão instaladas."
fi

echo ""
echo "=== [2/5] Configurando proteção contra CD-ROM virtual USB (quirk usb-storage) ==="
cat > /etc/modprobe.d/fl2000-storage.conf <<'EOF'
# Impede que dongles FL2000 com unidade virtual de drivers Windows sofram reset SCSI
options usb-storage quirks=1d5c:2000:i
EOF

echo ""
echo "=== [3/5] Copiando código-fonte patcheado para ${DKMS_DEST} ==="
mkdir -p "${DKMS_DEST}"
rsync -a --delete --exclude='.git' --exclude='.compat-build' --exclude='fl2000.ko' \
    "${DRIVER_SRC}/" "${DKMS_DEST}/"

# Remove eventual módulo manual antigo para evitar duplicidade com o DKMS
rm -f "/lib/modules/${RUNNING_KVER}/extra/fl2000.ko"

echo ""
echo "=== [4/5] Registrando e compilando módulo via DKMS ==="
if dkms status -m "${DKMS_NAME}" -v "${DKMS_VER}" | grep -q "${DKMS_NAME}"; then
    echo "Módulo ${DKMS_NAME}/${DKMS_VER} já registrado no DKMS; atualizando build..."
    dkms remove -m "${DKMS_NAME}" -v "${DKMS_VER}" --all || true
    mkdir -p "${DKMS_DEST}"
    rsync -a --delete --exclude='.git' --exclude='.compat-build' --exclude='fl2000.ko' \
        "${DRIVER_SRC}/" "${DKMS_DEST}/"
fi

dkms add -m "${DKMS_NAME}" -v "${DKMS_VER}"
systemctl enable dkms.service

TARGET_KVER=""
if [[ -d "/lib/modules/${RUNNING_KVER}/build" ]]; then
    TARGET_KVER="${RUNNING_KVER}"
else
    # Caso comum em instalação recém-formatada do Tumbleweed antes do primeiro reboot após atualizar kernel
    LATEST_BUILD="$(ls -1d /lib/modules/*/build 2>/dev/null | sort -V | tail -n 1 || true)"
    if [[ -n "${LATEST_BUILD}" ]]; then
        TARGET_KVER="$(basename "$(dirname "${LATEST_BUILD}")")"
        echo "Aviso: Os headers instalados pertencem ao kernel ${TARGET_KVER} (kernel em execução: ${RUNNING_KVER})."
    else
        echo "ERRO: Nenhum diretório /lib/modules/*/build encontrado. Rode 'sudo zypper dup' e tente novamente." >&2
        exit 1
    fi
fi

dkms build -m "${DKMS_NAME}" -v "${DKMS_VER}" -k "${TARGET_KVER}"
dkms install -m "${DKMS_NAME}" -v "${DKMS_VER}" -k "${TARGET_KVER}" --force

echo ""
echo "=== [5/5] Carregando o driver e verificando Secure Boot ==="
if [[ "${TARGET_KVER}" == "${RUNNING_KVER}" ]]; then
    # Se já estiver carregado, desvincula e recarrega limpo
    for intf in /sys/bus/usb/drivers/fl2000/[0-9]*:1.0; do
        [[ -e "$intf" ]] && basename "$intf" > /sys/bus/usb/drivers/fl2000/unbind 2>/dev/null || true
    done
    sleep 1
    modprobe -r fl2000 2>/dev/null || true

    if modprobe fl2000; then
        echo "Driver 'fl2000' carregado com sucesso no kernel atual (${RUNNING_KVER})!"
    else
        echo ""
        echo "ATENÇÃO: Não foi possível carregar o módulo 'fl2000' imediatamente."
        if command -v mokutil >/dev/null 2>&1 && mokutil --sb-state 2>/dev/null | grep -qi "enabled"; then
            echo "Motivo provável: O Secure Boot está ATIVADO na BIOS e a chave MOK do DKMS ainda não foi cadastrada."
            echo "Para autorizar a chave do DKMS no Secure Boot, execute:"
            echo "  sudo mokutil --import /var/lib/dkms/mok.pub"
            echo "Defina uma senha temporária, reinicie o PC e escolha 'Enroll MOK' na tela azul de boot."
        fi
        exit 1
    fi
else
    echo "Módulo compilado e instalado para o kernel ${TARGET_KVER}."
    echo "Reinicie o computador para subir no kernel ${TARGET_KVER} (ou rode 'sudo zypper dup && sudo reboot')."
fi

echo ""
echo "=== Status final do DKMS ==="
dkms status -m "${DKMS_NAME}"
echo ""
echo "Instalação concluída! Conecte o Knup KP-AD006 em uma porta USB 3.0."
