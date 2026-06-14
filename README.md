# thinkpad-fan-control

A practical, instant-response fan-control setup for the **Lenovo ThinkPad P14s
Gen 5 (AMD)** running Linux — built around [`thinkfan`](https://github.com/vmatare/thinkfan),
a `k10temp`-driven 7-level curve, an anticipatory spike bias, a permanent
`balanced` power-profile unit, and a Waybar drawer widget for manual override.

> Tuned specifically for the **P14s Gen 5 AMD**. The curve values, the sensor
> indices, and the Waybar `hwmon` path are all hardware-specific. On any other
> machine you **must** re-tune them (see [Safety](#safety)).

---

## The problem

Two things make the stock thermal behavior on this laptop frustrating:

1. **The EC fan sensor lags ~20 s on spikes.** The embedded controller's own
   temperature reading reacts slowly, so a sudden CPU load (compile, app launch,
   browser tab storm) spikes `k10temp` well before the fan spins up. By the time
   the EC notices, you've already taken a 15-20 s heat soak.

2. **`platform_profile` reverts to `performance` on reboot.** The ACPI platform
   profile silently flips back to `performance` after a reboot (or a BIOS flash),
   which raises the sustained power target and bakes the chassis — idle desk
   temps jump from the low 50s °C into the high 70s/low 80s °C until you notice
   and flip it back to `balanced`.

## The solution

- **Drive the fan off `k10temp` (Tctl), not the EC sensor.** `k10temp` reacts
  instantly, so `thinkfan` sees the spike the moment it happens.
- **A 7-level curve (rev 5).** Fan is always on above 44 °C; ordinary desk work
  (~54-55 °C) rides a steady level-2 base (~2960 rpm), matching the stock-EC
  steady point that kept the machine under 72 °C; full blast (level 7) engages
  above 74 °C, with a hard disengaged-max above 86 °C.
- **`-s 1 -b 15` anticipatory bias (overshoot-then-settle).** Poll every second
  and add a strong bias so a fast-rising temperature jumps the fan 2-3 levels
  *above* the steady-state target, then steps back down as the bias decays. The
  fan gets ahead of the spike instead of chasing it.
- **A permanent `balanced` profile unit.** A tiny `oneshot` systemd service
  re-asserts `platform_profile=balanced` on every boot, so the `performance`
  revert can never silently cook the machine again.
- **A Waybar drawer widget** for on-the-fly manual override — blast the fan,
  hand control back to `thinkfan`, fall back to EC auto, or pin a fixed level.

---

## The Waybar widget

A hover-drawer pill in Waybar that shows live fan **rpm** and CPU **°C**, color
coded by mode (preset / manual / max / auto). Controls on the status pill:

| Action            | Effect                                                          |
|-------------------|----------------------------------------------------------------|
| **Left click**    | **MAX blast** — stop thinkfan, set the fan `disengaged` (unregulated, ~5500 rpm) |
| **Right click**   | **Preset** — start thinkfan, hand control back to the rev-5 curve |
| **Middle click**  | **EC auto** — stop thinkfan, hand the fan to the EC firmware curve |
| **Scroll up/down**| **Manual level 0-7** — stop thinkfan and pin a fixed level     |

The status text shows `rpm` while on the preset curve, or `MAX` / `AUTO` / `Ln`
in the other modes. The drawer expands to reveal dedicated MAX / preset / EC-auto
buttons as well.

Privileged actions go through a small root helper (`/usr/local/bin/fanctl`) that
you are granted **passwordless sudo for exactly that one path** via a scoped
`/etc/sudoers.d/fanctl` entry — nothing else is unlocked.

---

## Files in this repo

| File                              | Purpose                                                                 |
|-----------------------------------|-------------------------------------------------------------------------|
| `thinkfan.yaml`                   | The 7-level `k10temp` curve (rev 5). Installs to `/etc/thinkfan.yaml`.   |
| `zz-args.conf`                    | systemd drop-in setting `THINKFAN_ARGS=-s 1 -b 15` (the spike bias).     |
| `fanctl`                          | Root helper the widget calls. Installs to `/usr/local/bin/fanctl`.       |
| `install-fanctl.sh`               | Installs `fanctl` + the scoped sudoers entry.                           |
| `fix-thermal-profile.sh`          | Installs the `balanced` profile `oneshot` systemd unit.                 |
| `waybar/FanControl.sh`            | Waybar-facing status JSON + click/scroll actions.                       |
| `waybar/UserModules.fan.jsonc`    | The Waybar module definitions (merge into your `UserModules`).          |
| `waybar/style.fan.css`            | The Waybar CSS for the widget (merge into your stylesheet).            |

---

## Install

> Replace `alex` in `install-fanctl.sh` and the file paths with your own
> username before running. Read each script first.

### 1. Install `thinkfan`

Use your distro's package manager:

```sh
# Arch
sudo pacman -S thinkfan        # or build it from the AUR

# Debian/Ubuntu
sudo apt install thinkfan

# Fedora
sudo dnf install thinkfan
```

**Enable EC fan control.** `thinkfan` writes to `/proc/acpi/ibm/fan`, which only
accepts level changes when the `thinkpad_acpi` module is loaded with
`fan_control=1`. Create the modprobe option and reload the module:

```sh
echo "options thinkpad_acpi fan_control=1" | sudo tee /etc/modprobe.d/thinkpad_acpi.conf
sudo modprobe -r thinkpad_acpi && sudo modprobe thinkpad_acpi
# verify: this should print fan status/level lines
cat /proc/acpi/ibm/fan
```

### 2. Place the curve

```sh
sudo cp thinkfan.yaml /etc/thinkfan.yaml
```

Confirm the sensor first — the curve reads `k10temp` index 1 (Tctl). List your
hwmon devices and adjust `indices:` if needed:

```sh
for h in /sys/class/hwmon/hwmon*; do echo "$h $(cat "$h/name")"; done
```

### 3. Install the spike-bias drop-in and enable thinkfan

```sh
sudo mkdir -p /etc/systemd/system/thinkfan.service.d
sudo cp zz-args.conf /etc/systemd/system/thinkfan.service.d/zz-args.conf
sudo systemctl daemon-reload
sudo systemctl enable --now thinkfan
```

The filename is intentionally `zz-args.conf` so it sorts *after* (and overrides)
any packaged `override.conf` that sets `-b 0`. Verify the args took effect:

```sh
systemctl show thinkfan -p Environment
journalctl -u thinkfan -b --no-pager | tail
```

### 4. Install the widget root helper + scoped sudoers

```sh
sudo bash install-fanctl.sh
```

This installs `fanctl` root-owned at `/usr/local/bin/fanctl` and writes a
**permanent, scoped** `/etc/sudoers.d/fanctl` entry granting passwordless sudo
for that one path only. It validates with `visudo -cf` and removes the entry
(leaving sudo untouched) if validation fails. Uninstall with:

```sh
sudo rm /etc/sudoers.d/fanctl /usr/local/bin/fanctl
```

### 5. Install the permanent balanced-profile unit

```sh
sudo sh fix-thermal-profile.sh
```

This creates and enables `platform-profile-balanced.service`, a `oneshot` unit
that writes `balanced` to `/sys/firmware/acpi/platform_profile` on every boot.
Re-confirm `platform_profile` after any BIOS flash.

### 6. Add the Waybar widget

```sh
cp waybar/FanControl.sh ~/.config/hypr/UserScripts/FanControl.sh
chmod +x ~/.config/hypr/UserScripts/FanControl.sh
```

Then merge the snippets:

- **Modules:** copy the keys from `waybar/UserModules.fan.jsonc` into your
  `~/.config/waybar/UserModules` (or wherever your modules live), and add
  `group/fan` to one of your bar's `modules-*` arrays.
- **Style:** append `waybar/style.fan.css` to your active Waybar stylesheet.
- Adjust the `temperature#fan` `hwmon-path-abs` to your machine's `k10temp`
  hwmon directory (it is a P14s-specific PCI path as shipped).

Reload Waybar (e.g. `killall -SIGUSR2 waybar`) and the fan pill should appear.

---

## Safety

**Messing with fan control can risk your hardware.** Disengaging the fan, pinning
a low manual level, or using a curve that is too lax can let your machine run hot
or thermal-throttle. Everything here is tuned for **one** specific laptop (the
ThinkPad P14s Gen 5 AMD) and one person's workload.

- The temperatures, levels, hysteresis, poll interval, and bias in `thinkfan.yaml`
  and `zz-args.conf` are starting points — **adapt them to your own hardware and
  watch your temps** (`watch -n1 sensors`) while you do.
- The MAX (`disengaged`) and manual modes hand you a loaded footgun: a pinned low
  level under sustained load will overheat. Use them deliberately.
- You run all of this **at your own risk.** Read every script before running it.

---

## License

MIT — see [`LICENSE`](LICENSE).
