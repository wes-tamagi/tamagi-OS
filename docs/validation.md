# Validate a Tamagi Change

*Model-agnostic validation guide (replaces the retired `.claude/skills/tamagi-validate/SKILL.md`). Every AI agent and human contributor must follow this checklist before claiming a change works or opening a commit that touches `system_files/`, `build_files/`, `live/`, `rust/`, `welcome/`, `skl/`, or `tests/`.*

"It builds" is the weakest claim this project can make. A change is validated only by a check that ran **on the image that contains the change** and passed. A check that was skipped, not run, or run on an older image counts as **not validated** — state that explicitly instead of rounding it up.

*(Rule borrowed from TunaOS's "green criteria": never report green from a build alone, and "never tested" is not "passed".)*

---

## 1. The Validation Chain

Run from the repository root, in this order. Each step depends on the previous one. Use the narrowest chain that exercises what you changed:

| Step | Command | Proves | Does not prove |
|---|---|---|---|
| 1 | `just lint` | ShellCheck, Python AST, anti-legacy CLI grep, and `pt/es/fr` i18n coverage | Anything at runtime |
| 2 | `just build` | `Tamagi-DxAI` OCI image builds, `cargo test --release --locked` passes inside build, `bootc container lint` + `rechunk` pass | That it boots |
| 3 | `just test` | Files, services, commands, and logic inside `Tamagi-DxAI` (`tests/image.sh`) | A real boot (`systemd` is not running) |
| 4 | `just test-desktop` | KWin (virtual backend) + plasmashell start for a new user and apply the Tamagi layout (menu icon, pinned apps) | Real GPU/DRM drivers, the login screen |
| 5 | `just test-installer-ui` | `tamagi-welcome --install` renders all pages in dark + light themes and produces valid answers | Real disk partitioning |
| 5b | `just test-firstrun-ui` | The first-login window (`tamagi-welcome`) renders its 10 pages in dark + light themes with the stub back ends (`output/firstrun-shots`) | Real installs |
| 6 | `just build-skl` / `just test-skl` | `SKL` (the school edition) builds and passes `tests/image.sh` | Classroom hardware |
| 7 | `just build-iso` | Multi-edition live ISO (`output/imagens_iso/tamagi_nova.iso`) is assembled from the built images | That it installs |
| 8 | `just test-iso` | Unattended VM install + boot of `Tamagi-DxAI` ISO passes `tests/vm_check.py` | Real hardware, Secure Boot keys, GPUs |

### Optional / targeted VM checks

- **SKL ISO:** `just test-iso-skl`
- **Installer, disk layout, `/var/home`:** `just test-preserve-home`
- **Update, rollback, boot-check, timers:** `just test-upgrade`
- **Live boot, dracut, kernel cmdline:** inspect `output/imagens_iso/vm-install.log` for `dracut Warning` / `deprecated` after `just test-iso`
- **Encrypted disk / TPM:** `bash tests/iso.sh output/imagens_iso/tamagi_nova.iso --tpm`

---

## 2. Rules Learned the Hard Way

- **Do not edit the tree while the chain runs.** `just build` reads `system_files/`, `build_files/`, `rust/`, and `welcome/`; `just test` reads `tests/`; `just build-iso` reads `live/`. Editing mid-chain produces an ISO that does not match the tested tree.
- **Do not run another `just` recipe in parallel, not even `just lint`.** `lint`, `test`, and `build-iso` mount the repository (or `output/`) with `:Z`, relabeling SELinux contexts for their own container; running `just lint` during `build-iso` causes `mksquashfs` to fail with `Permission denied`.
- **A new check in `tests/image.sh` requires a rebuilt image.** Add the check, rebuild, then test.
- **`tests/image.sh` runs without systemd.** `systemctl is-enabled` and `systemd-analyze verify` work; `systemctl show`, `status`, and `start` do not. Test unit *files* in `image.sh` and live behavior in `tests/vm_check.py`.
- **New user-facing text** must have entries in `system_files/usr/share/tamagi/i18n/{pt,es,fr}.tsv`, or `just lint` fails.
- **Never run `podman` or `distrobox` inside a `bwrap` sandbox** on the development machine: it corrupts the user's rootless podman state.
- **Do not `pkill -f <pattern>` from a shell line containing `<pattern>`:** kill by PID.
- **The ISO hash changes on every `just build-iso`:** never quote a hash while another run is writing `output/imagens_iso/tamagi_nova.iso`.
- **Destructive or security features** (`lease`, `reset`, `harden`) must have a dry-run/simulated mode for `tests/image.sh` *and* an honest note if the real path was not exercised in `vm_check.py`.

---

## 3. Reporting Format

For every step in your final report, state one of:
- **Passed** (with exact count, e.g., `441 ok, 0 failure(s)`),
- **Failed** (with the failing line), or
- **Not run**.

List separately what only **real hardware** can confirm (Wi-Fi/BT firmware, suspend/resume, GPU DRM/Vulkan, real TPM 2.0). Never claim "validated" as a whole when any relevant step was skipped.
