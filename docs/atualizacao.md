# Step-by-Step Guide — Atomic Update of Tamagi OS (`bootc` + GHCR)

> **You do not need to reinstall the system.**
> Tamagi is an atomic system (`bootc` + `composefs`): when you switch or update the OCI image, your home folder (`/var/home`), Flatpaks, devboxes, AI agents and settings stay intact.

---

## Part 1 — Publish the signed images to GitHub (GHCR)

Tamagi requires cryptographic signing (`cosign`, public keys in `cosign.pub` and `cosign-2.pub`) to accept any image coming from `ghcr.io/wes-tamagi`. The workflow `.github/workflows/build.yml` automatically builds, tests (`tests/image.sh`), publishes and signs both editions:

- **Tamagi-DxAI:** `ghcr.io/wes-tamagi/tamagi:latest`
- **SKL:** `ghcr.io/wes-tamagi/skl:latest`, also published as `ghcr.io/wes-tamagi/tamagi-skl:latest` (its name until 1.7.4: school machines installed then keep updating with no `bootc switch`)

### 1.1 Push the branch to GitHub

In the local repository:

```bash
git push origin feat/v1.5-dxai-skl
```

*(If the terminal asks for a login, authenticate first with `gh auth login` or set up your SSH key.)*

### 1.2 Check the signing secret (`SIGNING_SECRET`)

On GitHub, go to **Settings → Secrets and variables → Actions** in the `wes-tamagi/tamagi-OS` repository and confirm that these exist:

- `SIGNING_SECRET`: contents of the private key matching `cosign.pub` *(required — without it the workflow fails so it does not publish an image the machines would reject)*.
- `SIGNING_SECRET_2` *(optional)*: backup private key matching `cosign-2.pub`.

### 1.3 Merge into the `main` branch

The workflow `.github/workflows/build.yml` only publishes to GHCR from the default branch (`main`):

1. Open a Pull Request from `feat/v1.5-dxai-skl` → `main` (or merge into `main`).
2. Follow the **Actions → build** tab until both jobs (`dxai` and `skl`) turn green.

*(Tip: you can also trigger a new publication manually under **Actions → build → Run workflow** on the `main` branch.)*

### 1.4 Make the packages public on GitHub Packages

On the first publication, GHCR may create the packages as private. Since `bootc` runs as `root` without user credentials, the packages need to be public:

1. Go to the `wes-tamagi` profile/organization on GitHub → **Packages** tab.
2. Open the **`tamagi`** package → **Package settings** → **Change visibility** → **Public**.
3. Repeat the same for the **`skl`**, **`tamagi-skl`** and **`tamagi-nvidia`** packages.

---

## Part 2 — Migrate an already-installed machine (one time only)

If the computer was installed from an old local ISO that wrote `localhost/tamagi:latest`, run the command matching the installed edition **one time only**:

### Tamagi-DxAI

```bash
sudo bootc switch ghcr.io/wes-tamagi/tamagi:latest
systemctl reboot
```

### SKL

```bash
sudo bootc switch ghcr.io/wes-tamagi/skl:latest
systemctl reboot
```

### Check after rebooting

```bash
sudo bootc status
tamagi sys doctor
```

In `bootc status`, the `Booted image` field should show `ghcr.io/wes-tamagi/tamagi:latest` (or `skl:latest`; machines installed with 1.7.4 or earlier show `tamagi-skl:latest`, the same image).
On `Tamagi-DxAI`, the new features of this revision (native `mise`, `tamagi remove`, `tamagi install --native chrome`, `tamagi-fboot`, unified `tamagi-agent`) will already be active immediately.

---

## Part 3 — Day-to-day updates

After the initial `bootc switch`, you no longer need to run `bootc` manually. The system updates in the background (daily timer) or on demand with a single command:

```bash
tamagi update
```

This updates, in sequence:
1. **Automatic checkpoint** of the home folder (`snapper`, for `tamagi rewind`);
2. **Atomic system image** (`bootc` + Secure Boot verification and quarantine);
3. **Native layers** (`tamagi-layer rebuild`, if any `--native` packages are installed);
4. **Flatpaks** (`--user`);
5. **Distrobox boxes** (Fedora/Ubuntu/openSUSE/Arch);
6. **AI agents**, **`mise` runtimes**, **Homebrew** (if installed) and **Podman Quadlets (MCP)**.

### Useful `tamagi update` commands

| Command | What it does |
|---|---|
| `tamagi update` | Updates everything and prepares the new image for the next boot |
| `tamagi update --reboot` | Updates everything and reboots automatically if there is a new image |
| `tamagi update --soft-reboot` | Applies with a soft-reboot (or a full reboot if the kernel changed) |
| `tamagi update --system` | Updates only the atomic system image |
| `tamagi update check` | Checks whether there is a new image on GHCR without downloading |
| `tamagi update changes` | Shows what changes in the prepared image (kernel, COSMIC, packages) |
| `tamagi update status` | Shows automatic timers, the prepared image and quarantine |
| `tamagi update drop` | Discards a prepared update before rebooting |
| `tamagi update rollback` | Goes back to the previous image on the next boot |
| `tamagi update auto on\|off` | Turns automatic updates on or off |
| `tamagi update quarantine` | Lists digests blocked after a boot health failure |
| `tamagi update unquarantine` | Clears the quarantine list |

---

## Part 4 — New ISOs already point to GHCR

Since commit `dd52268`, the `Justfile` already defines as default:

- `TAMAGI_TARGET_IMGREF=ghcr.io/wes-tamagi/tamagi:latest`
- `TAMAGI_SKL_TARGET_IMGREF=ghcr.io/wes-tamagi/skl:latest`

Therefore, any ISO generated with `just build-iso` still installs **100% offline** from the payload embedded in the media, but the installed system already comes pointing to GHCR — skipping the `bootc switch` step.

---

## Part 5 — Quick troubleshooting

| Symptom | Likely cause | How to fix |
|---|---|---|
| `dial tcp [::1]:443: connect: connection refused` (`localhost/tamagi:latest`) | Machine installed from a local ISO without `TARGET_IMGREF` | Run **Part 2** (`sudo bootc switch ghcr.io/wes-tamagi/tamagi:latest`) |
| `unauthorized` or `denied` when downloading from `ghcr.io/wes-tamagi/...` | Package is still private on GitHub Packages | Run step **1.4** and change the visibility to **Public** |
| `Signature verification failed` / image rejected by `policy.json` | Image published without a valid `cosign` signature | Make sure `SIGNING_SECRET` is configured in GitHub Actions and republish through the `build.yml` workflow |
| System went back to the previous image on its own after rebooting | The health check (`tamagi-boot-check`) detected a failure and quarantined the digest | See the reason in `tamagi sys boot-report show` and check `tamagi update quarantine` |
