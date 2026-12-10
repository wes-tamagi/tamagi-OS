# Tamagi on Bazzite-DX

Post-install setup that brings Tamagi's AI agent isolation (`agent-jail`), local AI tools, and curated workflows onto **Bazzite-DX** while keeping `bootc` + `uupd` atomic automatic updates completely intact (zero RPM layering).

## Quick Install

From a GitHub Release or extracted USB bundle:

```bash
./tamagi-bazzite-setup.sh
```

Or one-liner from GitHub:

```bash
curl -fsSL https://raw.githubusercontent.com/wes-tamagi/tamagi-OS/main/migration/tamagi-bazzite-setup.sh | bash
```

Optional flags:
- `--with-ai-agents`: install coding agents (`claude`, `codex`, `qwen-code`, `opencode`) in user space
- `--with-flatpaks`: install curated Flathub apps
- `--with-devbox`: create the `tamagi-dev` Fedora Distrobox

## Future Derivative Image

See [DERIVATIVE-IMAGE.md](DERIVATIVE-IMAGE.md) for the ready-to-use prompt and `Containerfile` skeleton if you later decide to build a custom OCI image on top of `bazzite-dx`.
