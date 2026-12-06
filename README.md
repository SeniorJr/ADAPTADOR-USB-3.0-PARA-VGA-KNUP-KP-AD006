# Pack de Instalação — Dongle USB 3.0 para VGA Knup KP-AD006 (Fresco Logic FL2000DX)

Este pacote instala e configura automaticamente (via **DKMS**) o driver DRM/KMS moderno para o adaptador **Knup KP-AD006** (`ID 1d5c:2000`, chipset **Fresco Logic FL2000DX**) no **openSUSE Tumbleweed** (Kernel Linux `7.1+`, KDE Plasma / GNOME em Wayland ou X11).

---

## O que este pacote contém?

```text
knup-kp-ad006-opensuse-pack/
├── instalar.sh        # Instalador automático completo (dependências + DKMS + ativação)
├── desinstalar.sh     # Desinstalador limpo (descarrega módulo e limpa o DKMS)
├── README.md          # Este guia de instruções
├── driver-src/        # Código-fonte do fl2000-drm já corrigido para openSUSE + modo VGA puro
├── packages/          # Pacote RPM noarch do DKMS para contingência
└── patches/           # Patch documentado com todas as alterações feitas sobre o driver base
```

### Quais correções específicas já estão aplicadas em `driver-src/`?
1. **Compatibilidade com Kernel do openSUSE (`Makefile`):** ajusta a leitura dos cabeçalhos DRM na estrutura separada `/lib/modules/<kernel>/build` e `/lib/modules/<kernel>/source` usada pelo openSUSE.
2. **Modo Somente VGA sem chip HDMI (`fl2000_drv.c`, `fl2000_drm.c`, `fl2000_it66121.c`):** o driver base exigia o chip ponte HDMI `ITE IT66121`, inexistente na placa do Knup KP-AD006. O código foi adaptado para operar diretamente no conversor analógico interno (DAC) do FL2000DX quando o `IT66121` não está presente (mantendo compatibilidade caso outro adaptador híbrido HDMI+VGA seja conectado).
3. **Acionamento do DAC/PLL e Detecção em Placas VGA-Only (`fl2000_vga.c`, `fl2000_registers.c`):** placas *VGA-only* como o KP-AD006 não conectam o pino físico `MONITOR_STATUS` (bit 29), o que deixava o conector `VGA-1` como desconectado e mantinha o conversor analógico em *power-down*. O driver patcheado reporta `VGA-1` conectado, lê o EDID do monitor via barramento DDC (`0x50`) e aciona `FORCE_VGA_CONNECT` + `FORCE_DAC_PWRUP` automaticamente.
4. **Recompilação Automática (`dkms.conf`):** sempre que o `zypper dup` instalar um novo kernel, o módulo `fl2000.ko` é recompilado e instalado sem intervenção manual.

---

## Como instalar em uma instalação nova do openSUSE

### Passo 1 — Atualizar o sistema (recomendado em sistema recém-formatado)
No openSUSE Tumbleweed recém-instalado a partir de uma ISO, os pacotes `kernel-default-devel` do repositório correspondem sempre ao kernel mais recente. Se você acabou de formatar a máquina, atualize e reinicie primeiro para garantir que o kernel em execução seja o mesmo do `kernel-default-devel`:

```bash
sudo zypper dup
sudo reboot
```

### Passo 2 — Extrair (se estiver usando o `.tar.gz`) e rodar o instalador
Funciona em qualquer terminal (**bash**, **fish** ou **zsh**):

```bash
tar -xzf knup-kp-ad006-opensuse-pack.tar.gz
cd knup-kp-ad006-opensuse-pack
sudo ./instalar.sh
```

O script `instalar.sh` fará tudo sozinho:
1. Instala `gcc`, `make`, `rsync`, `kernel-default-devel` e `dkms` (caso ainda não estejam instalados).
2. Registra a regra `/etc/modprobe.d/fl2000-storage.conf` (evita *reset* USB em variantes com CD virtual).
3. Copia o código-fonte para `/usr/src/fl2000-0.0.1` e registra o módulo `fl2000/0.0.1` no DKMS.
4. Habilita o serviço `dkms.service` para atualizações futuras de kernel.
5. Compila, instala e carrega o módulo `fl2000` imediatamente — o monitor VGA já dará imagem na hora!

> **Importante:** Conecte sempre o **Knup KP-AD006** em uma **porta USB 3.0** (`5000M`, geralmente azul ou SS). Portas USB 2.0 não possuem largura de banda suficiente para resoluções Full HD (`1920x1080@60Hz`).

---

## Caso o Secure Boot esteja ATIVADO na nova instalação

Se na nova instalação o **Secure Boot** estiver **desativado** na BIOS/UEFI, tudo funcionará imediatamente sem etapas extras.

Se o **Secure Boot** estiver **ativado** (`mokutil --sb-state` exibir `SecureBoot enabled`), o DKMS assina o módulo automaticamente com a chave local `/var/lib/dkms/mok.pub`, mas você precisará autorizar essa chave uma única vez no UEFI:

```bash
sudo mokutil --import /var/lib/dkms/mok.pub
```
1. Digite uma senha simples temporária quando solicitado.
2. Reinicie o computador (`sudo reboot`).
3. Na tela azul do **MOK Manager** antes do boot: escolha **Enroll MOK** → **Continue** → **Yes** → digite a senha criada → **Reboot**.

---

## Comandos úteis de verificação e diagnóstico

Verificar se o dispositivo USB está em velocidade USB 3.0 (`5000M`) e vinculado ao driver `fl2000`:
```bash
lsusb -d 1d5c:2000
lsusb -t
```

Verificar se o DKMS está instalado para o kernel atual:
```bash
dkms status
```

Verificar o status do conector `VGA-1` e resoluções detectadas pelo EDID:
```bash
cat /sys/class/drm/card*-VGA-1/status
cat /sys/class/drm/card*-VGA-1/modes
```

Ver logs do driver no kernel:
```bash
journalctl -k | grep -i -E "fl2000|vga|edid"
```

---

## Como desinstalar

Caso queira remover completamente o driver e o registro do DKMS:

```bash
sudo ./desinstalar.sh
```
