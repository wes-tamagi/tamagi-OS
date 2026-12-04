# qwen_work.md — Actionable Tasks for Qwen 4.0 (`feat/v1.7.4`)

**Target branch:** `feat/v1.7.4`  
**Owner (final approval):** Wes  
**Mandatory rules:** Read [`AGENTS.md`](./AGENTS.md), [`AGENT-HANDOFF.md`](./AGENT-HANDOFF.md), and [`docs/validation.md`](./docs/validation.md) before starting.
- **English everywhere on GitHub:** All code comments, docs, logs, PRs, and commit messages must be in **English** (with user-facing UI translations in `system_files/usr/share/tamagi/i18n/{pt,es,fr}.tsv`).
- **Never push to `main`** and **do not commit/release without owner approval** (unless explicitly instructed by Wes).
- **Never run two `just` commands in parallel** (`:Z` SELinux relabeling breaks concurrent builds).
- **Never claim green without running the check** on the rebuilt image that contains the changes.

---

## Task 1 — Run the Full Validation Chain on `feat/v1.7.4` (Priority 1)

Recent changes on `feat/v1.7.4` have not yet been validated inside Podman/VM containers (`ai-profile`, 7-tool `mcp-tamagi-os`, `egress-guard` 2026 domains, `50-tamagi-pqc.conf`, LUKS2 `aes-xts-plain64 --key-size 512` + `fbcon=nodefer console=tty0`, `dev/Containerfile`, 3 new art wallpapers, and PT→EN standardization).

Run the following steps **strictly in order**, stopping to fix the root cause (never weaken a test) if any step fails:

```bash
just dev-build
just dev-test
just lint
just build
just test
just build-skl
just test-skl
just build-skl-fork
just test-skl-fork
just test-desktop
just test-installer-ui
just build-iso
just test-iso
just test-preserve-home
bash tests/iso.sh output/imagens_iso/tamagi_nova.iso --tpm
```

### Acceptance Criteria
- Every command above exits `0` with **0 failures**.
- Verify specifically that:
  - `tests/image.sh` passes the new checks for `ai-profile`, `mcp-tamagi-os` (7 tools + secret redaction), `egress-guard` (`api.z.ai`, `api.deepseek.com`, `api.moonshot.ai`, `api.minimax.io`, and custom `ai.toml` domain), `50-tamagi-pqc.conf`, and 13 art wallpapers (`2560x1440`).
  - `tests/iso.sh --tpm` boots cleanly with `fbcon=nodefer` and `console=tty0` in `/proc/cmdline` and LUKS2 `aes-xts-plain64` (512-bit key).
  - No `dracut Warning` or `deprecated` lines appear in `output/imagens_iso/vm-install.log`.

---

## Task 2 — Evaluate Removing `updates-testing` for `bootc` (`build_files/05-latest.sh`)

Per [`docs/arquitetura-recomendacoes.md`](./docs/arquitetura-recomendacoes.md) (Section 3.1), check whether Fedora 45 stable `updates` already ships `bootc >= 1.17.5`:

1. Inspect `build_files/05-latest.sh` and query the `bootc` version available in Fedora 45 `updates` vs `updates-testing`.
2. **If Fedora 45 stable `updates` already has `bootc >= 1.17.5`:** remove `--enablerepo=updates-testing` from `build_files/05-latest.sh`, update the checklist in `docs/arquitetura-recomendacoes.md`, and re-run `just lint && just build && just test`.
3. **If Fedora 45 stable is still `< 1.17.5`:** leave `build_files/05-latest.sh` untouched and report the exact versions found.

---

## Task 3 — Bump Version Metadata to `1.7.4` (After Tasks 1 & 2 Pass)

Once the tree is green on `feat/v1.7.4`:
1. Locate all `1.7.3` version strings in executable config and tests (`Containerfile`, `skl/Containerfile`, `tests/image.sh`, `README.md`).
2. Bump `TAMAGI_VERSION` cleanly to `1.7.4` (keeping codename `Kazunobu M`).
3. Re-run `just lint && just build && just test && just build-skl && just test-skl && just build-iso && just test-iso` on the `1.7.4` build.
4. Update [`RETURN.md`](./RETURN.md) with the **actual** `1.7.4` image sizes, ISO SHA-256 (`output/imagens_iso/tamagi_nova.iso.sha256`), and exact pass/fail/not-run table (explicitly listing real-hardware tests as **Not run locally**).

---

## Task 4 — Verify `tests/vm_check.py` Coverage for New `1.7.4` Features

1. Review the existing uncommitted diff in `tests/vm_check.py` (do not revert user changes).
2. Add lightweight, read-only VM assertions in `tests/vm_check.py` confirming on a booted system that:
   - `tamagi ai profile show --json` succeeds and defaults to `local`.
   - `ssh -G localhost` advertises `mlkem768x25519-sha256` first in `kexalgorithms`.
3. Confirm `just test-iso` passes with the new assertions.

---

## Task 5 — Reporting & Commit Preparation (Owner Gate)

When finished, **do not push or merge to `main`**. Report back with:
1. Exact pass/fail/not-run results for every validation step (with counts, e.g. `445 ok, 0 failure(s)`).
2. Exact `bootc` version check from Task 2.
3. Summary of any bugs found and fixed.
4. Proposed grouped Conventional Commits in English (for owner approval before committing):
   - `feat(ai): add multi-provider ai-profile router and 7-tool read-only MCP diagnostics`
   - `feat(security): enforce LUKS2 512-bit + fbcon=nodefer boot prompt and PQC hybrid SSH`
   - `feat(dev): add Fedora 45 development container and just dev-* recipes`
   - `art(wallpapers): add chi, meiyo, and yu illustrated wallpapers`
   - `docs: replace retired claude-* governance files with model-agnostic handoff and 1.7.4 specs`
   - `chore(i18n): standardize repository scripts, tests, and workflows to English`
