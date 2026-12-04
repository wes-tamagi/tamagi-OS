#!/usr/bin/bash
# Tests the installation ISO in a VM (QEMU/KVM), without root.
#
#   tests/iso.sh <iso>                 installs unattended onto the output/vm-test.qcow2 disk,
#                                      reboots from the disk and checks the installed system
#   tests/iso.sh <iso> --luks          the same, with an encrypted disk
#   tests/iso.sh <iso> --pt            the same, installing in Portuguese (pt_BR); also --es and --fr
#                                      (without an option, installs in English, the default language)
#   tests/iso.sh <iso> --tpm           encrypted disk with the key in the TPM (a virtual TPM,
#                                      swtpm): the system must boot without asking for the password
#   tests/iso.sh <iso> --tpm-pin       the same with TPM + PIN: boot asks for the PIN (not the password)
#   tests/iso.sh <iso> --upgrade       end-to-end automatic update: installs pointing at a local
#                                      registry with a new image, triggers the daily timer's service,
#                                      reboots into the new image and rolls back
#   tests/iso.sh <iso> --rollback      on the already installed disk, simulates a bad update and
#                                      checks that the system goes back to the good image on its own
#   tests/iso.sh <iso> --verify        only checks the already installed disk (--verify-luks if encrypted)
#   tests/iso.sh <iso> --interactive   opens the ISO in a window, to use the installer
#   tests/iso.sh <iso> --boot-disk     opens the already installed disk in a window
#
# The unattended installation uses `tamagi.autoinstall=` on the kernel line (see
# live/files/usr/libexec/tamagi-autoinstall); the created user is tamagi, password tamagi.
set -euo pipefail

ISO=${1:?path to the ISO}
MODE=${2:-auto}
OUT=$(cd "$(dirname "$ISO")" && pwd)
HERE=$(cd "$(dirname "$0")" && pwd)
DISK="$OUT/vm-test.qcow2"
VARS="$OUT/vm-test-vars.fd"
LUKS_PASS="disco-de-teste-123"
TPM_PIN="246810"
RAM=${TAMAGI_VM_RAM:-8G}
CPUS=${TAMAGI_VM_CPUS:-8}

[[ -f $ISO ]] || { echo "ISO not found: $ISO (run: just build-iso)" >&2; exit 1; }
[[ -w /dev/kvm ]] || { echo "no access to /dev/kvm" >&2; exit 1; }

CODE="" VARS_TEMPLATE=""
for pair in "/usr/share/edk2/x64/OVMF_CODE.4m.fd:/usr/share/edk2/x64/OVMF_VARS.4m.fd" \
            "/usr/share/edk2/ovmf/OVMF_CODE.fd:/usr/share/edk2/ovmf/OVMF_VARS.fd" \
            "/usr/share/OVMF/OVMF_CODE_4M.fd:/usr/share/OVMF/OVMF_VARS_4M.fd" \
            "/usr/share/OVMF/OVMF_CODE.fd:/usr/share/OVMF/OVMF_VARS.fd"; do
    if [[ -f ${pair%%:*} && -f ${pair##*:} ]]; then CODE=${pair%%:*}; VARS_TEMPLATE=${pair##*:}; break; fi
done
[[ -n $CODE ]] || { echo "UEFI firmware (edk2-ovmf) not found" >&2; exit 1; }

qemu() {
    qemu-system-x86_64 -enable-kvm -machine q35 -cpu host -smp "$CPUS" -m "$RAM" \
        -drive if=pflash,format=raw,readonly=on,file="$CODE" \
        -drive if=pflash,format=raw,file="$VARS" \
        -device virtio-net-pci,netdev=n0 -netdev user,id=n0 \
        -device qemu-xhci -device usb-tablet "$@"
}
disk_args=(-drive "file=$DISK,if=virtio,format=qcow2,discard=unmap")

# Virtual TPM (swtpm) for the --tpm mode. It exits when QEMU disconnects, so one is started per VM.
# The state (the sealed keys) lives in output/vm-tpm between the installation and the boot.
TPM_DIR="$OUT/vm-tpm"
tpm_args=()
start_tpm() {
    mkdir -p "$TPM_DIR"
    rm -f "$TPM_DIR/sock"
    podman rm -f tamagi-swtpm >/dev/null 2>&1 || true
    # The swtpm of this computer (swtpm package); the Tamagi image does not carry it.
    command -v swtpm >/dev/null || { echo "swtpm is missing on this computer (swtpm package)" >&2; exit 1; }
    swtpm socket --tpm2 --tpmstate dir="$TPM_DIR" --ctrl type=unixio,path="$TPM_DIR/sock" --daemon >/dev/null
    for _ in $(seq 50); do [[ -S $TPM_DIR/sock ]] && break; sleep 0.2; done
    [[ -S $TPM_DIR/sock ]] || { echo "swtpm did not start" >&2; exit 1; }
    # shellcheck disable=SC2054  # the commas belong to the QEMU arguments
    tpm_args=(-chardev "socket,id=chrtpm,path=$TPM_DIR/sock" -tpmdev emulator,id=tpm0,chardev=chrtpm -device tpm-tis,tpmdev=tpm0)
}
# shellcheck disable=SC2054  # the comma belongs to the QEMU argument
window=(-device virtio-vga-gl -display gtk,gl=on)

case "$MODE" in
    --interactive)
        [[ -f $DISK ]] || qemu-img create -q -f qcow2 "$DISK" 64G
        [[ -f $VARS ]] || cp "$VARS_TEMPLATE" "$VARS"
        qemu "${disk_args[@]}" -cdrom "$ISO" -boot d "${window[@]}"
        exit ;;
    --boot-disk)
        [[ -f $DISK ]] || { echo "no installed disk: run just test-iso first" >&2; exit 1; }
        qemu "${disk_args[@]}" "${window[@]}"
        exit ;;
    auto|--skl|--skl-os|--extra-disks|--luks|--tpm|--tpm-pin|--upgrade|--preserve-home|--pt|--en|--es|--fr|--verify|--verify-skl|--verify-skl-os|--verify-luks|--verify-tpm|--rollback) ;;
    *) echo "unknown mode: $MODE" >&2; exit 2 ;;
esac

# Builds a 64 GiB GPT disk simulating an old Tamagi installation (ESP 1G + /boot ext4 2G + Btrfs ostree)
# to validate the automatic preservation of /var/home and the EFI+boot merge in --preserve-home.
build_preserve_disk() {
    local target=$1 work raw p1 p2 p3
    work=$(mktemp -d)
    raw="$work/disk.raw"; p1="$work/p1.img"; p2="$work/p2.img"; p3="$work/p3.img"
    mkdir -p "$work/boot/grub2" \
             "$work/btrfs/ostree/deploy/default/var/home/tamagi/.snapshots/1/snapshot"
    printf '%s\n' 'TAMAGI-HOME-PRESERVED-OK' > "$work/btrfs/ostree/deploy/default/var/home/tamagi/preserved-marker.txt"
    printf '%s\n' '# preserved .bashrc' > "$work/btrfs/ostree/deploy/default/var/home/tamagi/.bashrc"
    printf '<?xml version="1.0"?>\n<snapshot>\n  <type>single</type>\n  <num>1</num>\n  <date>2026-11-20 12:00:00</date>\n  <description>pre-clean-install</description>\n</snapshot>\n' \
        > "$work/btrfs/ostree/deploy/default/var/home/tamagi/.snapshots/1/info.xml"
    printf 'set timeout=5\n' > "$work/boot/grub2/grub.cfg"
    truncate -s 64G "$raw"
    sfdisk -q "$raw" <<'GPT'
label: gpt
unit: sectors
start=2048, size=2097152, type=C12A7328-F81F-11D2-BA4B-00A0C93EC93B, name="EFI-SYSTEM"
start=2099200, size=4194304, type=0FC63DAF-8483-4772-8E79-3D69D8477DE4, name="boot"
start=6293504, size=127922176, type=0FC63DAF-8483-4772-8E79-3D69D8477DE4, name="fedora"
GPT
    truncate -s 1G "$p1" && mkfs.vfat -F 32 -n EFI-SYSTEM "$p1" >/dev/null
    truncate -s 2G "$p2" && mke2fs -q -t ext4 -F -L boot -d "$work/boot" "$p2" >/dev/null
    truncate -s $(( 127922176 * 512 )) "$p3"
    mkfs.btrfs -q -f -L fedora_tamagi -r "$work/btrfs" \
        -u rw:ostree/deploy/default/var/home/tamagi \
        -u rw:ostree/deploy/default/var/home/tamagi/.snapshots \
        -u ro:ostree/deploy/default/var/home/tamagi/.snapshots/1/snapshot "$p3"
    dd if="$p1" of="$raw" bs=1M seek=1 conv=notrunc,sparse status=none
    dd if="$p2" of="$raw" bs=1M seek=1025 conv=notrunc,sparse status=none
    dd if="$p3" of="$raw" bs=1M seek=3073 conv=notrunc,sparse status=none
    qemu-img convert -f raw -O qcow2 "$raw" "$target"
    rm -rf "$work"
}

EXTRA_DISK="$OUT/vm-extra.img"
extra_disk_args=()
if [[ $MODE == --extra-disks ]]; then
    rm -f "$EXTRA_DISK"
    exwork=$(mktemp -d)
    mkdir -p "$exwork/data"
    echo "EXTRA-DISK-PRESERVED-OK" > "$exwork/data/extra-marker.txt"
    truncate -s 2G "$EXTRA_DISK"
    sfdisk -q "$EXTRA_DISK" <<'GPT'
label: gpt
size=1900M, type=0FC63DAF-8483-4772-8E79-3D69D8477DE4, name="dados"
GPT
    part_img="$exwork/part.img"
    truncate -s 1900M "$part_img"
    mke2fs -q -t ext4 -F -L dados -d "$exwork/data" "$part_img" >/dev/null
    dd if="$part_img" of="$EXTRA_DISK" bs=1M seek=1 conv=notrunc,sparse status=none
    rm -rf "$exwork"
    extra_disk_args=(-drive "file=$EXTRA_DISK,if=virtio,format=raw")
fi
if [[ $MODE != --verify* && $MODE != --rollback ]]; then
echo "── 1/2  Unattended installation (${MODE#--})"
rm -f -- "$DISK" "$VARS" "$OUT/vm-install.log" "$OUT/vm-serial.sock" "$OUT/vm-qmp.sock"
if [[ $MODE == --tpm || $MODE == --tpm-pin ]]; then podman rm -f tamagi-swtpm >/dev/null 2>&1 || true; rm -rf "$TPM_DIR"; start_tpm; fi
if [[ $MODE == --preserve-home ]]; then
    build_preserve_disk "$DISK"
else
    qemu-img create -q -f qcow2 "$DISK" 64G
fi
cp "$VARS_TEMPLATE" "$VARS"
# Kernel and initramfs come from the ISO itself, so the kernel line can be passed.
boot=$(mktemp -d)
xorriso -osirrox on -indev "$ISO" -extract /boot/vmlinuz "$boot/vmlinuz" \
    -extract /boot/initrd.img "$boot/initrd.img" >/dev/null 2>&1
chmod u+w "$boot"/*
append="root=live:CDLABEL=TAMAGI_LIVE rd.live.image rd.overlay=1 enforcing=0"
append+=" console=ttyS0 systemd.unit=multi-user.target"
append+=" tamagi.autoinstall=/dev/vda tamagi.autoinstall.kargs=console=tty0,console=ttyS0"
[[ $MODE == --luks || $MODE == --tpm || $MODE == --tpm-pin ]] && append+=" tamagi.autoinstall.luks=$LUKS_PASS"
[[ $MODE == --tpm ]] && append+=" tamagi.autoinstall.tpm=1"
[[ $MODE == --tpm-pin ]] && append+=" tamagi.autoinstall.tpm=pin tamagi.autoinstall.tpmpin=$TPM_PIN"
[[ $MODE == --preserve-home ]] && append+=" tamagi.autoinstall.preserve_home=1"
[[ $MODE == --skl ]] && append+=" tamagi.edition=skl tamagi.autoinstall.student=aluno tamagi.autoinstall.homepage=https://escola.tamagi.test"
[[ $MODE == --skl-os ]] && append+=" tamagi.edition=skl-os tamagi.autoinstall.student=aluno tamagi.autoinstall.homepage=https://escola.tamagi.test"
[[ $MODE == --extra-disks ]] && append+=" tamagi.autoinstall.extra_disks=mnt"
if [[ $MODE == --upgrade ]]; then
    # Local registry (no TLS) with the "v2": the Tamagi image + one file. From the VM,
    # the computer running it is 10.0.2.2.
    IMG="${TAMAGI_IMAGE:-localhost/tamagi}:${TAMAGI_TAG:-latest}"
    echo "   preparing the local registry with the new image (v2)…"
    podman rm -f tamagi-registry >/dev/null 2>&1 || true
    podman run -d --rm --name tamagi-registry -p 127.0.0.1:5000:5000 docker.io/library/registry:2 >/dev/null
    ctx=$(mktemp -d)
    printf 'FROM %s\nRUN echo v2 > /usr/share/tamagi/teste-atualizacao\n' "$IMG" > "$ctx/Containerfile"
    podman build -q -t localhost/tamagi-teste-v2 "$ctx" >/dev/null
    # And the BAD image, for the automatic rollback: a required check that fails.
    printf 'FROM localhost/tamagi-teste-v2\nRUN printf "#!/bin/sh\\necho FAILED: bad test image\\nexit 1\\n" > /usr/lib/tamagi/boot-check/required.d/99-teste.sh && chmod +x /usr/lib/tamagi/boot-check/required.d/99-teste.sh\n' > "$ctx/Containerfile"
    podman build -q -t localhost/tamagi-teste-bad "$ctx" >/dev/null
    rm -rf "$ctx"
    podman push -q --tls-verify=false --compression-format zstd --compression-level 3 \
        --digestfile "$OUT/vm-upgrade.digest" localhost/tamagi-teste-v2 localhost:5000/tamagi:latest
    echo "   v2 published: $(cat "$OUT/vm-upgrade.digest")"
    append+=" tamagi.autoinstall.imgref=10.0.2.2:5000/tamagi:latest"
fi
[[ $MODE == --en || $MODE == --pt || $MODE == --es || $MODE == --fr ]] && append+=" tamagi.autoinstall.lang=${MODE#--}"
start=$SECONDS
timeout 3600 qemu-system-x86_64 -enable-kvm -machine q35 -cpu host -smp "$CPUS" -m "$RAM" \
    -drive if=pflash,format=raw,readonly=on,file="$CODE" \
    -drive if=pflash,format=raw,file="$VARS" \
    -device virtio-net-pci,netdev=n0 -netdev user,id=n0 \
    "${disk_args[@]}" "${extra_disk_args[@]}" "${tpm_args[@]}" -cdrom "$ISO" \
    -kernel "$boot/vmlinuz" -initrd "$boot/initrd.img" -append "$append" \
    -display none -serial "file:$OUT/vm-install.log" -no-reboot || true
rm -f -- "$boot/vmlinuz" "$boot/initrd.img"; rmdir "$boot"
echo "   took $(( (SECONDS - start) / 60 )) min; log at $OUT/vm-install.log"
if ! grep -aq 'TAMAGI-AUTOINSTALL: OK' "$OUT/vm-install.log"; then
    echo "   THE INSTALLATION FAILED. End of the log:"
    tail -n 40 "$OUT/vm-install.log" | sed 's/\x1b\[[0-9;]*[a-zA-Z]//g' | cut -c1-220
    exit 1
fi
echo "   installation complete ($(qemu-img info --output=json "$DISK" | python3 -c 'import json,sys; print(round(json.load(sys.stdin)["actual-size"]/2**30, 1))') GiB used on disk)"
fi
[[ -f $DISK ]] || { echo "no installed disk at $DISK" >&2; exit 1; }
rm -f -- "$OUT/vm-serial.sock" "$OUT/vm-qmp.sock"

# First-boot provisioning (tamagi-combustion.service): a second disk labelled
# "combustion" with a script, like an Aeon USB stick. Only valid on the first
# boot after installing; the --verify modes check what was left.
combustion_args=()
if [[ $MODE != --verify* && $MODE != --rollback && $MODE != --upgrade ]]; then
    stick=$(mktemp -d)
    mkdir "$stick/combustion"
    echo "arquivo ao lado do script" > "$stick/combustion/dado.txt"
    cat > "$stick/combustion/script" <<'SCRIPT'
#!/bin/bash
# combustion: network
set -e
{ echo "uid=$(id -u)"; echo "dado=$(cat dado.txt)"; echo "usr=$(touch /usr/teste 2>/dev/null && echo gravavel || echo somente-leitura)"; } > /etc/tamagi-combustion-teste
SCRIPT
    rm -f "$OUT/vm-combustion.img"
    truncate -s 8M "$OUT/vm-combustion.img"
    mkfs.vfat -n combustion "$OUT/vm-combustion.img" >/dev/null
    if command -v mcopy >/dev/null 2>&1; then
        mcopy -i "$OUT/vm-combustion.img" -s "$stick/combustion" ::/combustion
    else
        podman run --rm -v "$OUT:/out:Z" -v "$stick:/stick:ro,Z" "${TAMAGI_IMAGE:-localhost/tamagi}-live:${TAMAGI_TAG:-latest}" \
            mcopy -i /out/vm-combustion.img -s /stick/combustion ::/combustion
    fi
    rm -rf "$stick"
    combustion_args=(-drive "file=$OUT/vm-combustion.img,if=virtio,format=raw,readonly=on")
fi

echo "── 2/2  First boot of the installed system"
[[ $MODE == *tpm || $MODE == --tpm-pin ]] && start_tpm
qemu "${disk_args[@]}" "${extra_disk_args[@]}" "${combustion_args[@]}" "${tpm_args[@]}" -device virtio-vga -display none \
    -serial "unix:$OUT/vm-serial.sock,server=on,wait=off" \
    -qmp "unix:$OUT/vm-qmp.sock,server=on,wait=off" &
vm=$!
trap 'kill $vm 2>/dev/null || true; podman rm -f tamagi-swtpm tamagi-registry >/dev/null 2>&1 || true; podman rmi localhost/tamagi-teste-v2 localhost/tamagi-teste-bad >/dev/null 2>&1 || true' EXIT
sleep 2
if [[ $MODE == --rollback ]]; then
    echo "the automatic rollback is now proven together with the update: tests/iso.sh <iso> --upgrade" >&2
    exit 2
fi
if [[ $MODE == --upgrade ]]; then
    echo "   (automatic update: local registry -> staged image -> reboot -> rollback)"
    python3 "$HERE/vm_upgrade.py" "$OUT/vm-serial.sock" "$OUT/vm-qmp.sock" tamagi tamagi "$(cat "$OUT/vm-upgrade.digest")"
    exit
fi
luks=()
[[ $MODE == *luks ]] && luks=(--luks "$LUKS_PASS")
[[ $MODE == *tpm ]] && luks=(--tpm)
[[ $MODE == --tpm-pin ]] && luks=(--tpm-pin "$TPM_PIN")
[[ $MODE == --preserve-home ]] && luks+=(--preserved-file /var/home/tamagi/preserved-marker.txt)
[[ $MODE == --skl || $MODE == --verify-skl ]] && luks+=(--skl)
[[ $MODE == --skl-os || $MODE == --verify-skl-os ]] && luks+=(--skl --skl-name SKL)
[[ $MODE == --extra-disks ]] && luks+=(--extra-mount /mnt/dados/extra-marker.txt)
[[ $MODE == --en || $MODE == --pt || $MODE == --es || $MODE == --fr ]] && luks+=(--lang "${MODE#--}")
# Without a language option, the ISO installs in the image's default language (en; pt in the :ptbr variant).
[[ $MODE == --en || $MODE == --pt || $MODE == --es || $MODE == --fr ]] || luks+=(--lang "${TAMAGI_DEFAULT_LANG:-en}")
python3 "$HERE/vm_check.py" --serial "$OUT/vm-serial.sock" --qmp "$OUT/vm-qmp.sock" \
    --user tamagi --password tamagi --screenshot "$OUT/vm-greeter.png" "${luks[@]}"
