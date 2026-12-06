# Tamagi Launcher

A [pop-launcher](https://github.com/pop-os/launcher) plugin for the COSMIC
desktop. It is **only a launcher**: one more plugin in COSMIC's launcher
(`Super`), with no panel, bar or applet code and no resident process of its own.

| You type | You get |
|---|---|
| `dns`, `heal`, `update`… | strong matches among Tamagi's system actions, next to your apps (at most 3) |
| `t <words>` | every matching Tamagi action |
| `ia <question>` (or `ai <question>`) | **Ask the local AI**: opens a small terminal with `tamagi ai ask --local`, answered by the llama.cpp server on `127.0.0.1` |

The local-AI entry never uses a cloud provider, even when Tamagi's AI profile
(`tamagi ai profile`) points at one: `--local` uses only the llama.cpp server on
this machine and the model set in `~/.config/tamagi/ai.env`.

`?` is not used because pop-launcher already uses it for its plugin help list.

## On Tamagi OS (KDE Plasma)

Tamagi runs the same binary behind KRunner (`Super+A`): the D-Bus runner
`/usr/libexec/tamagi/krunner-tamagi` (registered in
`/usr/share/krunner/dbusplugins/org.tamagi.launcher.desktop`, started on demand
by D-Bus) speaks this plugin's protocol and shows its rows in KRunner. The
binary is in `/usr/libexec/tamagi/tamagi-launcher-plugin`. Actions come from
`/usr/share/tamagi/actions.toml` in English, Portuguese, Spanish and French.

## Elsewhere (any COSMIC system)

```bash
cargo build --release -p tamagi-launcher
install -Dm755 ../target/release/tamagi-launcher-plugin \
    ~/.local/share/pop-launcher/plugins/tamagi/tamagi-launcher-plugin
install -Dm644 plugin.ron ~/.local/share/pop-launcher/plugins/tamagi/plugin.ron
```

Without Tamagi:
- there is no `actions.toml`, so no action rows;
- the local-AI row appears only when a `tamagi` command is in `PATH`.

Point `TAMAGI_ACTIONS` at your own TOML file to bring your own actions (same schema as Tamagi's `actions.toml`).

## Options

- `TAMAGI_LANG` / `LANG`: language of the rows (`pt`, `es`, `fr`, otherwise English).
- `TAMAGI_LAUNCHER_ASK=0`: hide the local-AI row.
- `tamagi-launcher-plugin --list` / `--json`: print the actions it would offer.

## License

BSD-3-Clause, like the rest of Tamagi OS.
