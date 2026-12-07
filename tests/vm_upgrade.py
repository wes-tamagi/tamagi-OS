#!/usr/bin/python3
"""Proves the automatic update and the automatic rollback, end to end
(tests/iso.sh --upgrade), on bootc's systemd-boot + composefs scheme.

The system was installed by the ISO pointing at a local test registry
(10.0.2.2:5000, the computer running the VM), which holds a "v2" image: the
same Tamagi image plus one extra file. Here, inside the installed system:

  1. triggers the SAME service the timer triggers (tamagi-system-update);
  2. waits for the new image to be staged, without anyone asking;
  3. reboots and checks: the new image is in use, the health check passed,
     the previous one was kept, and a kernel parameter set on this machine
     carried over to the new image;
  4. publishes a BAD image (a required check that always fails), lets the
     service stage it and reboots: the system must try twice, put the image
     in quarantine and roll back to the v2 on its own;
  5. the service refuses to download the quarantined image again;

Usage: vm_upgrade.py <serial.sock> <qmp.sock> <user> <password> <v2-digest>"""
import json
import os
import re
import subprocess
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from vm_check import Serial, qmp  # noqa: E402

serial, qmp_sock, user, pw, want_digest = sys.argv[1:6]
MARKER = "/usr/share/tamagi/teste-atualizacao"
con = Serial(serial)
count = [0]
failures = []


def login(timeout=600):
    con.read_until([rb"login: $"], timeout)
    con.send(user + "\n")
    con.read_until([rb"[Pp]assword: ?$", rb"[Ss]enha: ?$", rb"[Cc]ontrase\xc3\xb1a: ?$", rb"[Mm]ot de passe ?: ?$"], 30)
    con.send(pw + "\n")
    time.sleep(3)
    con.send("exec env TERM=dumb PS1='' LANG=C.UTF-8 bash --norc --noprofile\n")
    time.sleep(1)
    con.send("stty -echo cols 250; echo __PRONTO__\n")
    con.read_until([rb"__PRONTO__\n"], 30)
    # The test lasts longer than sudo's password cache: in the test VM, passwordless sudo.
    run(f"echo '{pw}' | sudo -S sh -c 'echo \"{user} ALL=(ALL) NOPASSWD: ALL\" > /etc/sudoers.d/99-tamagi-teste; chmod 440 /etc/sudoers.d/99-tamagi-teste'", show=False)


def run(cmd, timeout=120, show=False):
    count[0] += 1
    mark = f"__FIM_{count[0]}__"
    con.send(f"{cmd}; echo {mark}$?\n")
    _, text = con.read_until([mark.encode() + rb"\d+\n"], timeout)
    body = text.rpartition(mark)[0].strip()
    if show:
        print(f"$ {cmd}\n{body}\n", flush=True)
    return body


def check(desc, ok, detail=""):
    print(f"   {'ok   ' if ok else 'FAIL'} {desc}" + (f"  [{detail[-400:]}]" if detail and not ok else ""), flush=True)
    if not ok:
        failures.append(desc)


def status():
    """bootc status in JSON. The serial console mixes kernel messages: take only the object."""
    raw = run("sudo bootc status --format json 2>/dev/null | tr -d '\\n'; echo")
    m = re.search(r"\{.*\}", raw)
    return json.loads(m.group(0))["status"] if m else {}


def digest(slot):
    try:
        return slot["image"]["imageDigest"]
    except (KeyError, TypeError):
        return ""


def reboot():
    con.send("sudo systemctl reboot\n")
    time.sleep(5)
    login()


def push_bad():
    """Swaps the test registry's image for the bad one; returns its digest."""
    out = os.path.join(os.path.dirname(serial), "vm-upgrade-bad.digest")
    subprocess.run(["podman", "push", "-q", "--tls-verify=false", "--compression-format", "zstd", "--compression-level", "3",
                    "--digestfile", out, "localhost/tamagi-teste-bad", "localhost:5000/tamagi:latest"], check=True)
    with open(out, encoding="utf-8") as fh:
        return fh.read().strip()


def staged_ready(st):
    slot = st.get("staged") or {}
    return "" if slot.get("downloadOnly") else digest(slot)


login()
st = status()
old = digest(st.get("booted"))
ref = (st.get("booted") or {}).get("image", {}).get("image", {}).get("image", "")
print(f"   info  in use: {old[:19]}…  source: {ref}", flush=True)
check("installed system is a bootc host (composefs), no pending update",
      bool((st.get("booted") or {}).get("composefs")) and not st.get("staged"), str(st)[:300])
check("the update source is the test registry", ref.startswith("10.0.2.2:5000/"), ref)
check("the image in use is not yet the v2", bool(old) and old != want_digest, old)
check("the v2 file does not exist yet", "nao" in run(f"test -e {MARKER} && echo sim || echo nao"))

# The test registry has no TLS: that is the only reason this file exists.
run("printf '[[registry]]\\nlocation = \"10.0.2.2:5000\"\\ninsecure = true\\n' | sudo tee /etc/containers/registries.conf.d/99-tamagi-teste.conf >/dev/null")
out = run("systemctl is-enabled tamagi-system-update.timer tamagi-boot-check.service; systemctl is-enabled rpm-ostreed-automatic.timer bootc-fetch-apply-updates.timer 2>&1 | grep -c '^enabled'")
check("automatic update on (Tamagi's timer; rpm-ostree's and bootc's off)", out.split() == ["enabled", "enabled", "0"], out)
out = run("stat -c %a /run/tamagi/bootc-status.json; tamagi update status | grep -c tamagi-system-update; tamagi update status | head -2 | tail -1")
check("image state published to the desktop (no root)", out.split()[0] == "644", out)
run("sudo /usr/libexec/tamagi/kargs --append-if-missing=tamagi.teste=1")

print("=== triggering the automatic update service (what the timer does every 6 h)", flush=True)
start = time.time()
run("sudo systemctl start tamagi-system-update.service", 1500, show=True)
staged = staged_ready(status())
check(f"new image staged on its own after {time.time() - start:.0f}s", bool(staged), run("sudo journalctl -b -u tamagi-system-update -o cat --no-pager | tail -12"))
check("the staged image is the registry's v2", staged == want_digest, f"{staged} != {want_digest}")
check("nothing changed in the running system (the switch only applies at boot)", "nao" in run(f"test -e {MARKER} && echo sim || echo nao"))
out = run("tamagi update status | tail -1; tamagi update changes --sem-ia 2>&1 | head -4")
check("the desktop knows about the ready image and what changes in it", "staged" in out and "Traceback" not in out and "não encontrada" not in out, out)
out = run("sudo /usr/libexec/tamagi/system-update --now 2>&1 | tail -1")
check("running again does not download again", "already up to date" in out, out)
out = run("tamagi update history 2>&1")
check("history records the staged update", "staged" in out, out)
out = run("tamagi update check 2>&1; echo rc=$?")
check("tamagi update check works without error", "Traceback" not in out and ("rc=0" in out or "rc=10" in out), out)
out = run("sudo tamagi update drop 2>&1")
check("tamagi-update drop discards the staged deployment", not staged_ready(status()), out)
out = run("tamagi update history 2>&1")
check("history records drop", "drop" in out, out)
out = run("tamagi update check 2>&1; echo rc=$?")
check("after drop, tamagi update check detects an update again", "New image available" in out and "rc=0" in out, out)
run("sudo systemctl start tamagi-system-update.service", 1500, show=True)
check("v2 re-staged after drop before the reboot", staged_ready(status()) == want_digest, str(staged_ready(status())))

print("=== rebooting into the new image", flush=True)
reboot()
for _ in range(60):          # the health check takes a few seconds
    if run("systemctl is-active tamagi-boot-check.service").endswith("active"):
        break
    time.sleep(3)
st = status()
check("after the reboot the image in use is the v2", digest(st.get("booted")) == want_digest, digest(st.get("booted")))
check("the v2 file exists", run(f"cat {MARKER} 2>&1").endswith("v2"))
check("the previous image was kept for rollback", digest(st.get("rollback")) == old, digest(st.get("rollback")))
out = run("systemctl is-active tamagi-boot-check.service; sudo cat /var/lib/tamagi/boot-state/good | cut -c1-12; sudo jq -r '.status.booted.composefs.verity[0:12]' /run/tamagi/bootc-status.json")
check("boot health check passed and marked the image as good", out.split()[0] == "active" and len(out.split()) == 3 and out.split()[1] == out.split()[2], out)
check("no service failed", run("systemctl --failed --no-legend --plain | awk '{print $1}' | tr '\\n' ' '") == "")
# Desktop switch (COSMIC 1.7.4 -> Plasma): the login screen follows the new image.
if "plasma" in run("test -e /usr/lib/systemd/system/plasmalogin.service && echo plasma || echo none"):
    out = run("systemctl is-active plasmalogin.service; readlink -f /etc/systemd/system/display-manager.service")
    check("after the switch from COSMIC the login screen is Plasma Login", out.split() == ["active", "/usr/lib/systemd/system/plasmalogin.service"], out)
check("this machine's kernel parameter carried over to the new image", run("grep -c 'tamagi.teste=1' /proc/cmdline").endswith("1"))
check("boot menu still without editing after the update (editor no)", run("sudo grep -c '^editor no' /efi/loader/loader.conf").endswith("1"))
check("/usr stays read-only", "recusado" in run("sudo touch /usr/teste-escrita 2>/dev/null && echo gravou || echo recusado"))
check("user data preserved (/var/home)", run(f"test -d /var/home/{user} && echo sim").endswith("sim"))
print("   info  " + run("systemd-analyze | head -1"), flush=True)

print("=== publishing a bad image and letting the service stage it", flush=True)
bad = push_bad()
run("sudo systemctl start tamagi-system-update.service", 1500)
check("the bad image was staged (nothing flags it before boot)", staged_ready(status()) == bad, run("sudo journalctl -b -u tamagi-system-update -o cat --no-pager | tail -6"))
print("=== rebooting into the bad image; it must roll back on its own", flush=True)
start = time.time()
con.send("sudo systemctl reboot\n")
back = False
while time.time() - start < 900 and not back:
    time.sleep(45)
    con.send("\n")
    try:
        login(120)
    except Exception:           # rebooted in the middle of login: try again
        continue
    back = digest(status().get("booted")) == want_digest
check(f"rolled back to the v2 on its own after {time.time() - start:.0f}s", back)
st = status()
check("the bad image is now the previous one, not in use", digest(st.get("rollback")) == bad, digest(st.get("rollback")))
out = run("cat /var/lib/tamagi/quarantine.list; ls /var/lib/tamagi/boot-failures/ | wc -l")
check("the bad image is in quarantine and there is a failure report", bad in out and out.split()[-1] != "0", out)
out = run("sudo journalctl -b -2 -u tamagi-boot-check -o cat --no-pager | grep -c 'trying once more'; sudo journalctl -b -1 -u tamagi-boot-check -o cat --no-pager | grep -c 'going back'")
check("there were two attempts: retry, then roll back", out.split() == ["1", "1"], out)
out = run("sudo /usr/libexec/tamagi/system-update --now 2>&1 | tail -1")
check("the service refuses to download the quarantined image again", "quarantine" in out and not status().get("staged"), out)
check("tamagi boot-report shows the failure", run("tamagi sys boot-report status | wc -l").split()[-1] not in ("", "0"))
check("no service failed after the rollback", run("systemctl --failed --no-legend --plain | awk '{print $1}' | tr '\\n' ' '") == "")

qmp(qmp_sock, {"execute": "quit"})
print()
if failures:
    print(f"RESULT: {len(failures)} failure(s): " + "; ".join(failures))
    sys.exit(1)
print("RESULT: ok — the automatic update stages the new image, the reboot switches atomically and a bad image rolls back on its own")
