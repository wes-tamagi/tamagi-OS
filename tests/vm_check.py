#!/usr/bin/python3
"""Checks the installed system inside the VM: logs in through the serial
console, runs commands and compares the answers; via QMP, takes a screenshot
of the login screen. Standard library only."""
import argparse
import json
import re
import socket
import sys
import time

ANSI = re.compile(rb"\x1b\[[0-9;?]*[a-zA-Z]|\x1b\][^\x07]*\x07|\r")


class Serial:
    def __init__(self, path):
        self.sock = socket.socket(socket.AF_UNIX)
        for _ in range(50):
            try:
                self.sock.connect(path)
                break
            except OSError:
                time.sleep(0.2)
        else:
            raise SystemExit(f"could not open the serial console {path}")
        self.sock.settimeout(1.0)
        self.buf = b""
        self.log = open(path + ".log", "wb")

    def read_until(self, patterns, timeout):
        """Reads until one of the patterns matches (byte regex). Returns (index, text)."""
        end = time.time() + timeout
        compiled = [re.compile(p) for p in patterns]
        while time.time() < end:
            clean = ANSI.sub(b"", self.buf)
            for i, rx in enumerate(compiled):
                m = rx.search(clean)
                if m:
                    text = clean[: m.end()]
                    self.buf = b""
                    return i, text.decode("utf-8", "replace")
            try:
                chunk = self.sock.recv(65536)
            except (socket.timeout, TimeoutError):
                continue
            if not chunk:
                break
            self.log.write(chunk)
            self.log.flush()
            self.buf += chunk
        tail = ANSI.sub(b"", self.buf)[-1500:].decode("utf-8", "replace")
        raise SystemExit(f"timed out waiting for {patterns}. End of console:\n{tail}")

    def send(self, text):
        self.sock.sendall(text.encode())


def qmp(path, *commands):
    s = socket.socket(socket.AF_UNIX)
    s.connect(path)
    f = s.makefile("rw")
    f.readline()
    out = []
    for cmd in ({"execute": "qmp_capabilities"},) + commands:
        f.write(json.dumps(cmd) + "\n")
        f.flush()
        while True:
            reply = json.loads(f.readline())
            if "return" in reply or "error" in reply:
                out.append(reply)
                break
    s.close()
    return out[1:]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--serial", required=True)
    ap.add_argument("--qmp", required=True)
    ap.add_argument("--user", required=True)
    ap.add_argument("--password", required=True)
    ap.add_argument("--luks")
    ap.add_argument("--tpm", action="store_true", help="encrypted disk that opens on its own via the TPM")
    ap.add_argument("--tpm-pin", help="encrypted disk with TPM + PIN: boot asks for this PIN")
    ap.add_argument("--lang", default="en")
    ap.add_argument("--screenshot")
    ap.add_argument("--preserved-file", help="expected file coming from a preserved /var/home")
    ap.add_argument("--skl", action="store_true", help="validate the SKL (school) edition")
    ap.add_argument("--skl-name", default="SKL", help="expected name in os-release for SKL")
    ap.add_argument("--extra-mount", help="expected file on a secondary disk mounted at /mnt/...")
    args = ap.parse_args()

    con = Serial(args.serial)
    start = time.time()
    if args.luks:
        con.read_until([rb"[Pp]lease enter passphrase[^\n]*:"], 240)
        print(f"   disk password prompt appeared after {time.time() - start:.0f}s")
        time.sleep(1)
        con.send(args.luks + "\n")
    if args.tpm_pin:
        # Boot asks for the TPM PIN, not the long disk password.
        i, _ = con.read_until([rb"PIN[^\n]*: ?", rb"[Pp]lease enter passphrase[^\n]*:"], 240)
        print(f"   {'PIN' if i == 0 else 'password (wrong)'} prompt appeared after {time.time() - start:.0f}s")
        if i != 0:
            print("FAIL: boot asked for the disk password instead of the TPM PIN")
            sys.exit(1)
        time.sleep(1)
        con.send(args.tpm_pin + "\n")
    con.read_until([rb"login: $"], 420)
    print(f"   login screen on the console after {time.time() - start:.0f}s")
    con.send(args.user + "\n")
    con.read_until([rb"[Pp]assword: ?$", rb"[Ss]enha: ?$", rb"[Cc]ontrase\xc3\xb1a: ?$", rb"[Mm]ot de passe ?: ?$"], 30)
    con.send(args.password + "\n")
    time.sleep(3)
    # Shell without a fancy prompt, so the console is easy to read.
    con.send("exec env TERM=dumb PS1='' bash --norc --noprofile\n")
    time.sleep(1)
    con.send("stty -echo; echo __PRONTO__\n")
    con.read_until([rb"__PRONTO__\n"], 30)

    counter = [0]

    def run(cmd, timeout=60):
        counter[0] += 1
        mark = f"__FIM_{counter[0]}__"
        con.send(f"{cmd}; echo {mark}$?\n")
        _, text = con.read_until([mark.encode() + rb"\d+\n"], timeout)
        body, _, rc = text.rpartition(mark)
        return body.strip(), int(rc.strip())

    def sudo(cmd, timeout=60):
        return run(f"echo '{args.password}' | sudo -S -p '' {cmd}", timeout)

    failures = []

    def check(desc, ok, detail=""):
        print(f"   {'ok   ' if ok else 'FAIL'} {desc}" + (f"  [{detail}]" if detail and not ok else ""))
        if not ok:
            failures.append(desc)

    # The greeter and the first-boot services take a few extra seconds.
    for _ in range(40):
        out, _ = run("systemctl is-active plasmalogin.service")
        if out == "active":
            break
        time.sleep(3)
    check("graphical login screen (Plasma Login) active", out == "active", out)

    out, _ = run("grep PRETTY_NAME /etc/os-release")
    if args.skl:
        check(f"installed system is {args.skl_name}", args.skl_name in out, out)
    else:
        check("installed system is Tamagi-DxAI", "Tamagi-DxAI" in out, out)
    out, _ = run("id -nG")
    check("user created on first boot, in the wheel group", "wheel" in out.split(), out)
    out, _ = sudo("sh -c 'test -e /etc/tamagi/install.conf && echo existe || echo apagado'")
    check("installer answers file was deleted", out.endswith("apagado"), out)
    out, _ = run("findmnt -rno FSTYPE,OPTIONS /sysroot")
    check("btrfs root with zstd compression", out.startswith("btrfs") and "compress=zstd" in out, out)
    check("root on the root subvolume", "subvol=/root" in out, out)
    out, _ = run("findmnt -rno FSTYPE,OPTIONS /var/home")
    check("/var/home is the home subvolume, with zstd compression", out.startswith("btrfs") and "subvol=/home" in out and "compress=zstd" in out, out)
    out, _ = run("for d in /var/lib/containers /var/cache /var/log /var/lib/libvirt/images /var/lib/flatpak; do findmnt -rno TARGET,OPTIONS \"$d\"; done | tr '\\n' ';'")
    check("state subvolumes (/var/lib/containers, cache, log, VM images) isolated from the root; no var-flatpak",
          all(s in out for s in ("subvol=/var-containers", "subvol=/var-cache", "subvol=/var-log", "subvol=/var-libvirt")) and "var-flatpak" not in out, out)
    out, _ = run("stat -c %i \"$HOME\"; ls -Zd /var/home | cut -d' ' -f1")
    check("the user folder was born as a btrfs subvolume (snapshots)", out.split()[0] == "256", out)
    check("SELinux label of /var/home", "home_root_t" in out, out)
    out, _ = sudo("sh -c 'snapper list-configs 2>&1 | tail -n +3 | tr -s \" \" | tr \"\\n\" \";\"'")
    check("snapper: home folder snapshots enabled on first boot", "/var/home/" in out, out)
    out, _ = sudo("sh -c 'ls /efi/loader/entries >/dev/null 2>&1; findmnt -rno FSTYPE,SIZE /efi; lsblk -rno PARTLABEL,FSTYPE /dev/vda | grep -c ext4; bootctl is-installed 2>&1; bootctl status 2>/dev/null | grep -m1 -i \"Product:\"'")
    # 2 GiB ESP on disks smaller than 80 GiB (the test disk has 64 GiB), 4 GiB on larger ones.
    efi_size = re.search(r"^vfat (\S+)$", out, re.M)
    efi_ok = (bool(efi_size) if args.preserved_file else bool(efi_size) and efi_size.group(1) in ("2G", "2.0G", "1.9G", "1.99G")) and "\n0\n" in out + "\n" and "yes" in out and "systemd-boot" in out
    efi_label = "unified EFI partition at /efi (no ext4 /boot), with systemd-boot" if args.preserved_file else "2 GiB EFI partition (disk < 80 GiB) at /efi, no /boot partition, with systemd-boot"
    check(efi_label, efi_ok, out)
    if args.preserved_file:
        out, _ = sudo(f"sh -c 'cat {args.preserved_file!r}; echo; stat -c \"%U:%G %C\" {args.preserved_file!r}'")
        check("preserved file in /var/home with correct owner and SELinux context", "TAMAGI-HOME-PRESERVED-OK" in out and f"{args.user}:{args.user}" in out and "user_home_t" in out, out)
        out, _ = sudo("sh -c 'snapper -c home-tamagi list 2>&1 || tamagi sys rewind snap list 2>&1'")
        check("preserved snapshot (#1) appears after reinstallation", "1 " in out or "preserv" in out, out)
    out, _ = run("tr ' ' '\\n' < /proc/cmdline | grep -c '^composefs.digest='")
    check("system booted via bootc's composefs backend", out.strip().endswith("1"), out[-200:])
    out, _ = sudo("sh -c 'cat /var/lib/tamagi/combustion-done 2>&1; test -e /etc/tamagi/first-boot && echo marca-ficou || echo marca-apagada'")
    check("first-boot provisioning ran once and deleted the mark", "marca-apagada" in out and "No such file" not in out, out)
    teste, _ = sudo("sh -c 'cat /etc/tamagi-combustion-teste 2>/dev/null | tr \"\\n\" \" \"'")
    if "ok (" in out or teste:
        check("combustion/script from the combustion-labelled disk ran as root, with the files alongside",
              "uid=0" in teste and "dado=arquivo ao lado do script" in teste and "usr=somente-leitura" in teste, teste + " | " + out)
    out, _ = run("lsblk -rno TYPE,FSTYPE | sort -u | tr '\\n' ' '")
    if args.luks or args.tpm or args.tpm_pin:
        check("encrypted disk (LUKS)", "crypt btrfs" in out and "crypto_LUKS" in out, out)
        tbl, _ = sudo("dmsetup table --target crypt")
        check("dm-crypt bypasses its work queues (no_read/no_write_workqueue)",
              "no_read_workqueue" in tbl and "no_write_workqueue" in tbl, tbl[-300:])
    else:
        check("disk without encryption (as requested)", "crypt" not in out, out)
    cmdline, _ = run("cat /proc/cmdline")
    if args.tpm:
        # Getting here without typing the disk password is already the main test.
        check("disk opened by the TPM, no password (rd.luks.options=...tpm2-device=auto)", "tpm2-device=auto" in cmdline, cmdline)
        out, _ = sudo("sh -c 'systemd-cryptenroll $(blkid -t TYPE=crypto_LUKS -o device | head -1) 2>&1 | tr -s \" \" | tr \"\\n\" \";\"'")
        check("LUKS with two accesses: password (fallback) and TPM", "password" in out and out.count("tpm2") == 1, out)
        for _ in range(20):
            seal, _ = run("systemctl is-active tamagi-tpm-seal.service; test -e /etc/tamagi/tpm-seal && echo pendente || echo feito")
            if "activating" not in seal:
                break
            time.sleep(3)
        detail, _ = sudo("journalctl -b -u tamagi-tpm-seal -o cat --no-pager | tail -5")
        sb, _ = run("mokutil --sb-state 2>&1 | head -1")
        check("first boot decides the TPM PCR (automatic mode)", seal.endswith("feito") and "failed" not in seal, seal + " | " + detail)
        out, _ = sudo("sh -c 'cryptsetup luksDump --dump-json-metadata $(blkid -t TYPE=crypto_LUKS -o device | head -1)'")
        pcrs = re.findall(r'"tpm2-pcrs"\s*:\s*\[([^\]]*)\]', out)
        if "SecureBoot enabled" in sb:
            check("Secure Boot on: TPM key bound to PCR 7", [p.strip() for p in pcrs] == ["7"], f"{sb} | {pcrs}")
        else:
            # Secure Boot off: PCR 7 protects nothing and would only lock the
            # disk after changing firmware, shim or MOK (the Aeon bug).
            check("Secure Boot off: TPM key without PCR (does not lock after updates)", [p.strip() for p in pcrs] == [""], f"{sb} | {pcrs}")
    if args.tpm_pin:
        out, _ = sudo("sh -c 'cryptsetup luksDump --dump-json-metadata $(blkid -t TYPE=crypto_LUKS -o device | head -1)'")
        pcrs = re.findall(r'"tpm2-pcrs"\s*:\s*\[([^\]]*)\]', out)
        check("TPM + PIN: key with PIN and no PCR (does not lock after updates)", '"tpm2-pin":true' in out.replace(" ", "") and [p.strip() for p in pcrs] == [""], out[-400:])
        seal, _ = run("test -e /etc/tamagi/tpm-seal && echo pendente || echo nada")
        check("TPM + PIN: nothing to seal on first boot", seal.endswith("nada"), seal)
    out, _ = sudo("cat /efi/loader/loader.conf")
    check("boot menu without kernel line editing (editor no)", re.search(r"^\s*editor\s+no\b", out, re.M) is not None, out)
    for karg in ("init_on_alloc=1", "slab_nomerge", "vsyscall=none", "quiet", "loglevel=3", "rd.systemd.show_status=auto"):
        check(f"kernel argument {karg}", karg in cmdline.split(), cmdline)
    # The installer appends options after the compression (",noatime"): the beginning is what counts.
    check("kernel argument rootflags with subvol=root and compress=zstd:1",
          any(a.startswith("rootflags=") and "subvol=root" in a and "compress=zstd:1" in a for a in cmdline.split()), cmdline)
    out, _ = sudo("bootc status --format json 2>/dev/null | python3 -c 'import json,sys; s=json.load(sys.stdin)[\"status\"]; print(s[\"booted\"][\"image\"][\"image\"][\"image\"], \"bootcHost\" if s[\"booted\"][\"composefs\"] else s[\"type\"])'")
    check("bootc recognizes the system (bootcHost)", "bootcHost" in out, out)
    # The serial console mixes kernel messages into the output: look for the reference.
    ref = re.search(r"^(\S+/\S+) bootcHost", out, re.M)
    ref = ref.group(1) if ref else ""
    check("update source identified", bool(ref), out)
    print("   info  update source: " + ref)
    if ref and not ref.startswith("localhost/"):
        up, _ = sudo("timeout 180 bootc upgrade --check 2>&1 | tail -4")
        print("   info  bootc upgrade --check:\n      " + up.replace("\n", "\n      "))
        unpublished_fork = ref.startswith("ghcr.io/wes-tamagi/skl:") and "403 Forbidden" in up
        check("bootc queries the update registry",
              unpublished_fork or (bool(re.search(r"No changes|Update available|Digest|Total", up)) and "rror" not in up), up)
    out, _ = run("getenforce")
    check("SELinux in Enforcing mode", out == "Enforcing", out)
    out, _ = run("sysctl -n kernel.kptr_restrict kernel.yama.ptrace_scope vm.max_map_count | tr '\\n' ' '")
    check("hardening and performance sysctls applied", out.split() == ["2", "1", "2147483642"], out)
    out, _ = run("localectl status | tr -s ' ' | tr '\\n' ';'")
    want = {"pt": ("pt_BR.UTF-8", "br-abnt2", "America/Sao_Paulo"), "en": ("en_US.UTF-8", "us", "UTC"),
            "es": ("es_ES.UTF-8", "es", "Europe/Madrid"), "fr": ("fr_FR.UTF-8", "fr", "Europe/Paris")}[args.lang]
    check(f"language {want[0]} and keyboard {want[1]}", f"LANG={want[0]}" in out and f"Keymap: {want[1]}" in out, out)
    out, _ = run("bash -lc '. /usr/libexec/tamagi/i18n; t Quit'")
    check("Tamagi tools in the installed language", out.splitlines()[-1:] == [{"pt": "Sair", "en": "Quit", "es": "Salir", "fr": "Quitter"}[args.lang]], out)
    out, _ = run("timedatectl show -p Timezone --value")
    zone = want[2]
    check(f"timezone {zone}", out == zone, out)
    out, _ = run("hostnamectl hostname")
    want_host = "skl" if args.skl else "tamagi-dxai"
    check("computer name", out in (want_host, "tamagi"), out)
    if args.extra_mount:
        out, _ = sudo(f"sh -c 'cat {args.extra_mount!r}; grep -E \" /(var/)?mnt/\" /etc/fstab'")
        check("secondary disk mounted automatically at /mnt/... with nofail and intact data",
              "EXTRA-DISK-PRESERVED-OK" in out and "nofail" in out, out)
    out, _ = run("swapon --noheadings --show=NAME | head -1")
    check("swap on zram", "zram" in out, out)
    out, _ = run("systemctl is-enabled firewalld; systemctl is-active firewalld")
    check("firewall active", out.split() == ["enabled", "active"], out)
    out, _ = run("test -s /etc/ld.so.cache && systemctl show ldconfig.service -p Result --value")
    check("ldconfig: /etc/ld.so.cache intact and no boot failure", out.strip() in ("success", "exec-condition"), out)
    out, _ = run("tamagi ai mcp list | grep -c memory; /usr/libexec/tamagi/egress-guard --check-host api.anthropic.com:443")
    check("tamagi-mcp and egress-guard ready on the installed system", out.splitlines() == ["1", "ALLOW"], out)
    out, _ = run("tamagi ai profile show --json | jq -r '.profile'")
    check("AI provider profile defaults to local on a fresh install", out.strip() == "local", out)
    out, _ = run("ssh -G localhost | awk '/^kexalgorithms /{split($2,a,\",\"); print a[1]}'")
    check("PQC SSH: mlkem768x25519-sha256 advertised first in kexalgorithms", out.strip() == "mlkem768x25519-sha256", out)
    out, _ = run("systemctl --failed --no-legend --plain | awk '{print $1}' | tr '\\n' ' '")
    if out.strip():
        why, _ = sudo("sh -c 'for u in %s; do journalctl -b -u $u -o cat --no-pager | tail -6; done'" % out.strip())
        out = f"{out.strip()} | {why}"
    check("no service failed at boot", out == "", out)
    out, _ = run("systemctl is-active tuned.service tuned-ppd.service | tr '\\n' ' '")
    check("power profiles (tuned + tuned-ppd) active", out.split() == ["active", "active"], out)
    out, _ = run("stat -c %C /var/log/tuned")
    check("SELinux label of /var/log/tuned", "tuned_log_t" in out, out)
    out, _ = sudo("find /boot /sysroot -xdev -maxdepth 2 -context '*unlabeled_t*' 2>/dev/null | tr '\\n' ' '")
    check("no folder without an SELinux label in /boot and /sysroot", out == "", out)
    out, _ = sudo("ausearch -m avc -ts boot 2>/dev/null | grep -c unlabeled_t")
    check("no SELinux denial for an unlabeled file", out.splitlines()[-1:] == ["0"], out)
    if args.skl:
        out, _ = run("id -nG aluno; grep -qx 'User=aluno' /etc/plasmalogin.conf.d/20-tamagi-skl.conf && grep -qx 'Relogin=false' /etc/plasmalogin.conf.d/20-tamagi-skl.conf && echo autologin-ok")
        check("SKL: student account created without sudo, in the nopasswdlogin group and with automatic login", "wheel" not in out and "nopasswdlogin" in out and "autologin-ok" in out, out)
        out, _ = sudo("sh -c 'awk -F: \"\\$1 == \\\"aluno\\\" {print \\$2}\" /etc/shadow'")
        check("SKL: student account truly without a password (not locked with !)", out.strip() == "", repr(out))
        out, _ = run("systemctl is-enabled sshd.service cockpit.socket | tr '\\n' ' '")
        check("SKL: remote access for teacher/principal (SSH + Cockpit)", out.strip() == "enabled enabled", out)
        out, _ = run("jq -r '[.PasswordManagerEnabled, .BookmarkBarEnabled, .BrowsingDataLifetime[0].time_to_live_in_hours, .HomepageLocation] | join(\"|\")' /etc/chromium/policies/managed/tamagi-skl.json")
        check("SKL: Chromebook Chromium policy (no passwords, favorites bar, 15d=360h history, homepage)", out.strip() == "false|true|360|https://escola.tamagi.test", out)
        out, _ = run("command -v plasma-discover chromedriver llama-server virsh | wc -l")
        check("SKL: no Discover, chromedriver, llama-server or libvirt", out.strip() == "0", out)
        out, _ = sudo("sh -c 'tamagi sys skl status; lsattr /var/home/aluno/.config/environment.d/10-tamagi-skl-kiosk.conf 2>&1; lsattr -d /var/home/aluno/.config/environment.d 2>&1; cat /var/home/aluno/.config/environment.d/10-tamagi-skl-kiosk.conf'")
        check("SKL: student's panel locked (KDE Kiosk, chattr +i)", "Panel locked  : yes" in out and out.count("----i") >= 2 and "XDG_CONFIG_DIRS=/usr/share/tamagi/skl-kiosk:" in out, out)
        # The student renames ~/.config away (allowed: the student owns it) and
        # logs in again (user@ restarts): the lock must be back before Plasma starts.
        out, _ = sudo("sh -c 'u=$(id -u aluno); runuser -u aluno -- mv /var/home/aluno/.config /var/home/aluno/.config-escape; "
                      "systemctl stop user@$u.service; systemctl start user@$u.service; sleep 2; "
                      "lsattr /var/home/aluno/.config/environment.d/10-tamagi-skl-kiosk.conf 2>&1; "
                      "runuser -u aluno -- env XDG_RUNTIME_DIR=/run/user/$u systemctl --user show-environment | grep ^XDG_CONFIG_DIRS'")
        check("SKL: renaming ~/.config does not survive the next login (lock re-applied by user@)", "----i" in out and "XDG_CONFIG_DIRS=/usr/share/tamagi/skl-kiosk:" in out, out)
    else:
        out, _ = run("command -v virsh qemu-kvm cockpit-bridge gnome-disks rclone btm gamescope >/dev/null && systemctl is-enabled cockpit.socket virtqemud.socket tamagi-layer-units.service | tr '\\n' ' '")
        check("native DxAI (Cockpit/libvirt/QEMU, gnome-disks, rclone, btm, gamescope) and layers enabled", out.strip() == "enabled enabled enabled", out)
    # A real layer, end to end (tamagi-layer in Rust): installs a small
    # package on top of the image, checks that it appears and undoes it.
    sudo("-v")
    out, rc = run("tamagi-layer add teste cowsay 2>&1 | tail -3; command -v cowsay; tamagi-layer list | grep -c '^teste '", 600)
    check("native layer: tamagi-layer add installs and activates a package", "/usr/bin/cowsay" in out.split() and out.split()[-1:] == ["1"], out[-400:])
    sudo("-v")
    out, rc = run("tamagi-layer remove teste 2>&1 | tail -1; command -v cowsay | wc -l; tamagi-layer list | grep -c '^teste '")
    check("native layer: tamagi-layer remove undoes it", out.split()[-2:] == ["0", "0"], out[-300:])
    if args.skl:
        out, _ = run("systemctl is-enabled tamagi-system-update.timer")
        check("SKL: system update timer on", out.strip() == "enabled", out)
    else:
        out, _ = run("systemctl is-enabled tamagi-system-update.timer; systemctl --user is-enabled tamagi-autoupdate.timer flatpak-user-update.timer")
        check("automatic update: all three timers on", out.split() == ["enabled"] * 3, out)
        out, _ = run("systemctl --user list-timers --all --no-legend 2>/dev/null | grep -c tamagi-autoupdate")
        check("user update timer scheduled", out == "1", out)
    out, _ = run("readlink -f /usr/share/wallpapers/Tamagi/contents/images_dark/*.png /usr/share/wallpapers/Tamagi/contents/images/*.png")
    check("default wallpaper is the crest", out.split() == ["/usr/share/backgrounds/tamagi/ipe-mon.png", "/usr/share/backgrounds/tamagi/ipe-light-mon.png"], out)
    out, _ = run("tamagi sys shield harden status | head -1")
    check("tamagi-harden: balanced mode", "equilibrado" in out or "balanced" in out, out)
    if args.skl:
        out, _ = run("chromium-browser --version; tamagi pkg browser installed")
        check("SKL: native Chromium ready without ChromeDriver", "Chromium" in out and "chromium:native" in out, out)
    else:
        out, _ = run("chromium-browser --version; chromedriver --version; tamagi pkg browser installed; grep -c '/etc/chromium/tamagi.conf' /etc/chromium/chromium.conf")
        check("native Chromium + ChromeDriver + Google account ready",
              "Chromium" in out and "ChromeDriver" in out and "chromium:native" in out and out.splitlines()[-1:] == ["1"], out)
    # distrobox boxes: on the read-only host the generated command must be accepted
    # by podman (distrobox 1.8.2.5 generated ":ro:rslave", which podman 6 refuses).
    out, _ = run("distrobox create --yes --dry-run --name teste --image docker.io/library/ubuntu:26.04 2>&1 | grep -c ':ro:rslave'")
    check("distrobox generates volumes that podman accepts", out.splitlines()[-1:] == ["0"], out)
    out, _ = run("cat /sys/block/vda/queue/scheduler")
    print(f"   info  virtual disk I/O scheduler: {out}")
    out, _ = sudo("bootc status 2>&1 | head -6")
    print("   info  bootc status:\n      " + out.replace("\n", "\n      "))

    if args.screenshot:
        time.sleep(8)
        r = qmp(args.qmp, {"execute": "screendump", "arguments": {"filename": args.screenshot, "format": "png"}})
        print(f"   screenshot: {args.screenshot}" if "return" in r[0] else f"   screenshot failed: {r[0]}")

    if args.tpm:
        # With the key already bound to PCR 7, the second boot must also open on its own.
        con.send(f"echo '{args.password}' | sudo -S -p '' systemctl reboot\n")
        time.sleep(8)
        i, _ = con.read_until([rb"login: $", rb"[Pp]lease enter passphrase[^\n]*:"], 420)
        check("second boot opens the disk via the TPM, no password", i == 0)

    qmp(args.qmp, {"execute": "quit"})
    print()
    if failures:
        print(f"RESULT: {len(failures)} failure(s): " + "; ".join(failures))
        sys.exit(1)
    print("RESULT: ok — the ISO installs unattended and the installed system boots as expected")


if __name__ == "__main__":
    main()
