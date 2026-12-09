# Touch Bar

The Touch Bar is driven from **userspace**. No kernel module, no DKMS, no
`apple-ibridge`, no `apple-touchbar`.

`t1-touchbar-daemon.py` talks to the Apple T1 iBridge over `hidraw` and reads
key events from `evdev`. The T1's interface 1.2 already enumerates as an ordinary
boot keyboard, so the only missing pieces were setting the strip's mode and
drawing to it — both of which are hidraw writes.

## Components

| File | Installed as | Role |
|---|---|---|
| `files/touchbar/t1-touchbar-daemon.py` | `/usr/local/sbin/t1-touchbar-daemon` | root daemon: display, modes, Fn keymap, media keys, OSD state file |
| `files/touchbar/t1-osd-relay.py` | `~/.local/bin/t1-osd-relay.py` | per-user Plasma OSD relay |
| `files/touchbar/systemd/t1-touchbar.service` | `/etc/systemd/system/t1-touchbar.service` | system unit for the daemon |
| `files/touchbar/systemd/t1-osd-relay.service` | `~/.config/systemd/user/t1-osd-relay.service` | user unit for the relay |
| `files/touchbar/udev/99-t1-touchbar.rules` | `/etc/udev/rules.d/99-t1-touchbar.rules` | start the daemon when the T1 appears |
| `files/touchbar/udev/39-usbmuxd.rules` | `/etc/udev/rules.d/39-usbmuxd.rules` | override for distros whose stock rule unconfigures the iBridge (not installed on Fedora 45) |

## Install

```bash
sudo ./features/touchbar/install.sh
# or
sudo ./install.sh --only touchbar
```

The installer:

1. Installs `99-t1-touchbar.rules`. It installs the `39-usbmuxd.rules` override
   only when the distro's stock rule would unconfigure `05ac:8600`
   (Debian/Ubuntu). Fedora 45's stock rule already keeps the T1 configured.
2. Installs the daemon and the system unit.
3. Enables the unit and reloads udev.
4. Installs and enables the OSD relay for the desktop user.
5. Runs `py_compile`, `systemd-analyze verify`, and `udevadm verify`.

## Verify

```bash
systemctl status t1-touchbar
journalctl -fu t1-touchbar
```

Healthy startup looks like the daemon finding both hidraw nodes and the input
devices. Press a brightness key and watch the OSD state file:

```bash
cat /run/t1-touchbar-osd
journalctl --user -u t1-osd-relay -f
```

### Fn switching

Hold **Fn** and press the number row. The strip should show F1–F12, and the keys
should emit real F1–F12 rather than media keys. Verify with:

```bash
sudo evtest
# choose "Apple SPI Keyboard (debounced)" if the debounce filter is installed,
# otherwise "Apple SPI Keyboard"
```

Press Fn+1: expect `KEY_F1`, not `KEY_BRIGHTNESSDOWN`.

### udev

- `05ac:8600` — working iBridge. The `99` rule starts the service.
- `05ac:1281` — DFU/recovery with no firmware. The rule deliberately does not
  match it.
- usbmuxd must not set `bConfigurationValue=0` on `05ac:8600`. On Fedora 45 the
  stock `/usr/lib/udev/rules.d/39-usbmuxd.rules` already has a T1 exception
  (`5ac/8600 -> bConfigurationValue=1`), so no override is installed. Debian and
  Ubuntu packages lack that exception; there the feature installs the packaged
  `39-usbmuxd.rules`, which must sort **before** `99-t1-touchbar.rules`.

## How the Fn fix works

Two independent problems had to be fixed.

### 1. The debounce filter steals the keyboard

`kb-debounce.service` calls `EVIOCGRAB` on `Apple SPI Keyboard` and re-emits a
clone named `Apple SPI Keyboard (debounced)`. A grab is exclusive: the original
device stops delivering events. The daemon therefore watches **both** names and
reads `KEY_FN` from whichever one is delivering events.

Names (event numbers are not stable and are never hard-coded):

- `Apple SPI Keyboard`
- `Apple SPI Keyboard (debounced)`
- `Apple SPI Touchpad`
- `Apple Inc. iBridge`

### 2. The strip maps F1–F12 to media keys

The strip's HID usages `0x3a`–`0x45` (F1–F12) are mapped directly to media
keycodes. The daemon rewrites that part of the HID report descriptor keymap so
the strip emits F-key usages instead.

Discovery now keys on the **HID scancode** (usage page `0x07`), not on a byte
offset, so retargeting is idempotent and survives re-runs.

`FnKeymap` snapshots the startup keymap and restores it on exit instead of
assuming F1–F12 is the natural default.

Relevant values:

- Strip scancodes for F1–F12: `3a000700` … `45000700`.
- Media keycodes: `224, 225, 120, 204, 229, 230, 165, 164, 163, 113, 114, 115`.
- `FN_MEDIA` maps the F-key codes `59…68, 87, 88` back to media codes for the
  base mode.

## OSD

The root daemon cannot reach the user's D-Bus session: the session socket lives
in a `0700` runtime directory and `dbus-broker` rejects another uid's
connection. So the daemon publishes a single line to `/run/t1-touchbar-osd`:

```
screen 42
kbd 70
```

`t1-osd-relay.py`, running inside the desktop session, polls that file and calls:

- `org.kde.osdService.brightnessChanged`
- `org.kde.osdService.keyboardBrightnessChanged`

The system unit sets `ProtectSystem=strict`, which makes `/run` read-only, so it
explicitly re-opens the directory:

```ini
ReadWritePaths=/run
```

Without that line the daemon works but cannot publish brightness changes.

## Daemon arguments

```text
--base-mode spcl        mode used for normal operation (default: spcl)
--fn-mode fn            mode used while Fn is held (default: fn)
--idle-timeout 60       seconds before dimming
--dim-timeout 60        seconds before turning off
--osd                   publish brightness changes to /run/t1-touchbar-osd
--no-media-keys         do not translate media keys
--no-backlight          do not drive the keyboard backlight
--oneshot               apply --display / --base-mode once and exit
--display on|dim|off    display state for --oneshot
--wait 15               seconds to wait for hidraw nodes
--debug                 verbose logging
```

The installed unit runs:

```text
/usr/local/sbin/t1-touchbar-daemon --base-mode spcl --fn-mode fn \
    --idle-timeout 60 --dim-timeout 60 --osd
```

## Troubleshooting

### Service is inactive

```bash
systemctl status t1-touchbar
journalctl -u t1-touchbar -n 80
ls -l /dev/hidraw* /dev/input/event*
```

- No hidraw nodes → check the usbmuxd rules and `lsusb | grep 05ac:8600`. On
  Fedora inspect `/usr/lib/udev/rules.d/39-usbmuxd.rules`; on Debian/Ubuntu
  inspect `/etc/udev/rules.d/39-usbmuxd.rules`.
- Nodes exist but the daemon cannot open them → check whether another process
  grabbed the device (`sudo fuser -v /dev/hidraw*`).
- Started too early → the daemon waits `--wait` seconds; udev also restarts it.

### Fn does not switch

- Is `kb-debounce` installed? Confirm the `(debounced)` device exists:
  `grep -A3 'Apple SPI Keyboard' /proc/bus/input/devices`.
- Watch the daemon log for `fn down` / `fn up` and `mode ->`.
- Verify events with `sudo evtest` on the right device.

### OSD does not appear

```bash
cat /run/t1-touchbar-osd
systemctl --user status t1-osd-relay
journalctl --user -u t1-osd-relay -n 50
```

- File missing → daemon not running with `--osd`, or the unit lacks
  `ReadWritePaths=/run`.
- File changes but no OSD → `dbus-send` missing, or not running under Plasma.
  The relay targets `org.kde.plasmashell` specifically.

### The strip stays lit after stopping the daemon

The unit runs `--oneshot --display off` in `ExecStopPost`. Run it manually:

```bash
sudo /usr/local/sbin/t1-touchbar-daemon --oneshot --display off
```

## Uninstall

```bash
sudo ./features/touchbar/install.sh --uninstall
```

This disables the units, removes the daemon/units/udev rules, removes the OSD
relay for the desktop user, and removes the `39-usbmuxd.rules` override only if
this installer added it and it still matches the packaged copy. The T1 keyboard
continues to work as a normal keyboard.

## Provenance

The daemon and the original units come from
[mythopoeic/macbookpro14-3-linux](https://github.com/mythopoeic/macbookpro14-3-linux)
at commit `5b507f5`. Our changes are reviewable in
`files/touchbar/patches/`. See [../ATTRIBUTION.md](../ATTRIBUTION.md).
