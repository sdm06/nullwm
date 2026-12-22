# nullwm

A minimal Wayland window manager written in Zig for the `river` (`river-window-management-v1`) compositor protocol.

## Requirements

- Zig `0.17.1`
- `river` (`>= 0.6.0-dev` with `river-window-management-v1`, `river-xkb-bindings-v1`, and `river-layer-shell-v1`)
- `wayland`, `wayland-protocols`, `pkg-config`

## Build & Install

```sh
zig build --prefix ~/.local
```

Run standalone via `river`:

```sh
river -c ~/.local/bin/nullwm
```

On startup, `nullwm` executes `~/.config/nullwm/autostart.sh` if present.

## Keybindings

### Windows & Layout
- `Super + Return`: Spawn terminal (`footclient`)
- `Super + Q`: Close focused window
- `Super + J` / `Super + K`: Focus next / previous window
- `Super + Z`: Promote focused window to master
- `Super + H` / `Super + L`: Decrease / increase master split ratio
- `Super + Space`: Toggle floating mode
- `Super + F`: Toggle fullscreen

### Tags
- `Super + 1..9`: Focus tag `1..9`
- `Super + Shift + 1..9`: Move focused window to tag `1..9`
- `Super + 0`: Show all tags

### Session & Tools
- `Super + D`: Application launcher (`fuzzel`)
- `Super + V`: Clipboard history (`cliphist` + `fuzzel`)
- `Super + P`: Password menu (`passmenu`)
- `Super + B`: System monitor (`btop`, floating)
- `Super + Shift + V`: Service status (`vsv`, floating)
- `Super + S`: Region screenshot (`grim` + `slurp`)
- `Super + Shift + S`: Fullscreen screenshot (`grim`)
- `Super + Shift + R`: Reload autostart (`~/.config/nullwm/autostart.sh`) and relayout
- `Super + Escape` / `Super + Shift + BackSpace`: Power menu
- `Super + Shift + L`: Lock screen (`waylock` via `~/.local/bin/lockscreen`)
- `Super + Shift + E`: Exit session

## License

MIT
