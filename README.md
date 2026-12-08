# Night Light for Omarchy

An always-on night light for [Omarchy](https://omarchy.org) 4: a moon in the
bar, a full temperature panel, and no schedules or timers anywhere.

![Night Light panel](screenshot.png)

## What it does

- **Bar widget** — moon icon plus the live temperature. Click opens the panel,
  scroll changes the temperature by 100K, right-click toggles the light.
- **Panel** — temperature slider (1500–5800K), six presets, on/off switch,
  and keyboard navigation.
- **Persistent** — the chosen temperature is saved and re-applied whenever the
  shell starts. There is no schedule; the light stays on at your temperature
  until you turn it off.
- **Self-contained** — the `nightlight` helper ships inside the plugin, so
  `omarchy plugin add` installs everything it needs.

It drives [hyprsunset](https://github.com/hyprwm/hyprsunset), which Omarchy
already uses for its own night light.

## Install

```bash
omarchy plugin add https://github.com/vsriaravindan/omarchy-nightlight --enable
```

When prompted for a bar section, pick `right` (or place it later):

```bash
omarchy bar move sri.nightlight --section right --index 0
```

Optionally expose the same control as a CLI:

```bash
ln -sf ~/.config/omarchy/plugins/sri.nightlight/nightlight ~/.local/bin/nightlight
```

### Two recommended config tweaks

The widget works without these, but they make the "always on, keep my
temperature" behavior complete:

1. **No `profile` blocks in `~/.config/hypr/hyprsunset.conf`.** A timed profile
   would re-apply its own temperature at the scheduled time (for example every
   midnight), overriding the temperature you picked. Comments only is fine:

   ```
   # Night light is controlled by the bar widget / nightlight CLI.
   ```

2. **Re-apply the saved state at login** — in `~/.config/hypr/autostart.lua`:

   ```lua
   o.launch_on_start("/home/<you>/.local/bin/nightlight apply")
   ```

   This runs before the shell is up; the plugin runs `apply` too, so the
   temperature survives a fresh boot either way.

## Usage

| Action | Result |
| --- | --- |
| Left-click the moon | Open/close the panel |
| Scroll on the moon | ±100K |
| Right-click the moon | Night light on/off |
| Slider | Pick any temperature, applied on release |
| Presets | 1900K, 2700K, 3400K, 4000K, 4800K, 5500K |
| Panel arrows | ←/→ or ↑/↓ adjust by 100K, Enter toggles |

CLI:

```bash
nightlight status              # enabled=true / temperature=3400
nightlight set 3400            # apply and remember
nightlight on | off | toggle
nightlight inc | dec [step]
nightlight apply               # re-apply the saved state
```

Shell IPC:

```bash
omarchy-shell sri.nightlight status
omarchy-shell sri.nightlight setTemperature 3400
omarchy-shell sri.nightlight enable
omarchy-shell sri.nightlight disable
```

State lives in `~/.local/state/omarchy/nightlight/state`.

## Restarts

The state file is read by both the Hyprland autostart entry and the plugin's
`Component.onCompleted`, so a reboot, a logout, or `omarchy restart shell`
restores your temperature. hyprsunset is started automatically if it is not
running.

## Uninstall

```bash
omarchy plugin remove sri.nightlight
rm -f ~/.local/bin/nightlight
rm -rf ~/.local/state/omarchy/nightlight
```

Then undo the two config tweaks above if you made them.

## Notes

- Built for Omarchy 4.5 (Quickshell shell). The plugin id is `sri.nightlight`.
- Uses only public shell APIs: `Panel`, `KeyboardPanel`, `BarIconButton`,
  `PanelHero`, `PanelSlider`, `ToggleSwitch`, `ShellIpc`, and `Process`.
- MIT licensed.
