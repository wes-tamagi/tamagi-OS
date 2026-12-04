# Practical Guide — Git, Merge, Release and Publication on GHCR (Tamagi OS)

Standard repository flow to develop on a branch, validate, merge into `main`, publish a new version to GHCR (so `tamagi update` pulls it automatically) and create the Release on GitHub.

---

## Golden rule

- **Never develop directly on `main`.** Always work on a branch (`feat/v1.7.4`, `fix/...`).
- The workflow [.github/workflows/build.yml](../.github/workflows/build.yml) **only publishes and signs to GHCR (`:latest`) when there is a push to `main`**.
- If `main` falls behind your branch, `tamagi update` on installed machines will keep pulling the previous version.

---

## 1. Prepare the branch and validate locally

Before committing and pushing, run the necessary checks:

```bash
just lint
just build && just test
just build-skl && just test-skl
```

If there is a version change (e.g. `1.7.3` → `1.7.4`), update `TAMAGI_VERSION` in `Containerfile`, `tests/image.sh`, `system_files/usr/libexec/tamagi/mcp-tamagi-os` and `system_files/usr/share/tamagi/skl-tab-guard/manifest.json`.

---

## 2. Commit and push the working branch

```bash
git status -sb
git add -A
git commit -m "feat(v1.7.4): resumo curto em inglês"
git push -u origin feat/v1.7.4
```

*(Commit standard: `<type>(<scope>): <description>` in English — e.g. `feat(...)`, `fix(...)`, `refactor(...)`, `docs(...)`.)*

---

## 3. Merge into `main`, create the tag and publish

If there are uncommitted local files in the directory (Git warns *"Your local changes would be overwritten by checkout"*), save them first with `stash`:

```bash
git stash push -u -m "rascunhos-locais"
```

Then merge into `main`, create the tag and push everything:

```bash
git checkout main
git pull origin main
git merge --no-ff feat/v1.7.4 -m "Merge branch 'feat/v1.7.4' (v1.7.4)"
git tag -a v1.7.4 -m "Tamagi 1.7.4"
git push origin main v1.7.4
```

This `git push origin main v1.7.4` automatically triggers GitHub Actions (`build.yml`), which:
1. Builds **Tamagi-DxAI** (`ghcr.io/wes-tamagi/tamagi:latest`) and **Tamagi-SKL** (`ghcr.io/wes-tamagi/tamagi-skl:latest`);
2. Runs `tests/image.sh` on both images;
3. Publishes to GHCR and signs with **cosign**.

---

## 4. Create the Release in English on GitHub

Pushing the tag creates the tag, but it does not appear under the **Releases** tab until you create the Release:

```bash
gh release create v1.7.4 \
  --latest \
  --title 'Tamagi OS 1.7.4 ("Kazunobu M") — Título curto em inglês' \
  --notes '## Highlights (v1.7.3 → v1.7.4)

- Item 1 in English
- Item 2 in English

### Updating an Existing Installation
```bash
tamagi update
```'
```

---

## 5. Follow the build on GitHub Actions and update the machine

Follow the status from the terminal:

```bash
gh run list --workflow build.yml -L 3
```

To see the details of the most recent run:

```bash
gh run view "$(gh run list --workflow build.yml -L 1 --json databaseId --jq '.[0].databaseId')"
```

**Important:** wait for both jobs (`dxai` and `skl`) to finish with **`completed / success`** (including the **`Assinar a imagem`** step). Only then run on the installed machine:

```bash
tamagi update
```

*(If the machine was installed from a local build pointing to `localhost/...`, switch the source to GHCR one time only: `sudo bootc switch ghcr.io/wes-tamagi/tamagi:latest` or `tamagi-skl:latest`.)*

---

## 6. Open the next working branch

After the push to `main`, leave `main` immediately for the next cycle:

```bash
git checkout -b feat/v1.7.5
```

If you had saved files in the stash in step 3 and want to restore them:

```bash
git stash pop
```

*(To discard a stash you no longer need: `git stash drop`.)*

---

## Quick troubleshooting

| Problem | Cause | How to fix |
|---|---|---|
| `git checkout main` blocked by a modified file | Uncommitted local changes | `git stash push -u -m "temp"` before the checkout |
| `tamagi update` pulls an old version | `main` did not receive the merge/push or the `build.yml` workflow is still running | Check `git log -n 1 origin/main` and `gh run list --workflow build.yml -L 3` |
| `bootc` rejects the image signature | `tamagi update` ran during `Publicar` before `Assinar a imagem` finished | Wait for the job to turn green (`success`) and run `tamagi update` again |
| Version does not appear under Releases on GitHub | Only the tag was pushed, without `gh release create` | Run `gh release create vX.Y.Z --latest ...` |
