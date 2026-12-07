# Tamagi Status as a Flatpak

The same app the image ships as `/usr/bin/tamagi-status-window`, for systems that
want it from a Flatpak repository (`org.tamagi.Status`, KDE runtime 6.11).

```bash
# Cargo crates for the offline build (re-run whenever Cargo.lock changes):
python3 flatpak-cargo-generator.py ../Cargo.lock -o cargo-sources.json
flatpak-builder --user --install --force-clean build-dir org.tamagi.Status.json
```

`flatpak-cargo-generator.py` comes from flatpak/flatpak-builder-tools (the KDE
Rust Flatpak tutorial uses the same tool).

Permissions, and why:

- `--filesystem=host-os:ro`: the host's `/usr/share/tamagi/i18n` translations
  (as `/run/host/usr/share/...`). `/run/host/os-release` is always there.
- `--talk-name=org.freedesktop.Flatpak`: `flatpak-spawn --host cat
  /run/tamagi/bootc-status.json`, the deployment status tamagi-update
  publishes for the desktop. The app only reads that one file; it runs no
  other host command.
