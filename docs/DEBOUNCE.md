# Keyboard debounce

An optional filter that removes keyboard chatter (double keypresses from a
worn switch) without replacing hardware.

- Upstream: [markdborden/kb-debounce](https://github.com/markdborden/kb-debounce) (MIT)
- Installed script: `/usr/local/bin/kb-debounce.py`
- Unit: `/etc/systemd/system/kb-debounce.service`
- Service type: **system** service (root), not a user service

## Why a system service

The root Touch Bar daemon reads `KEY_FN` from the filter's virtual clone. A
system service keeps both the real keyboard and the clone in the system scope,
so the daemon can read them without cross-session D-Bus or permission tricks.

The unit is deliberately ordered before the Touch Bar unit:

```ini
# t1-touchbar.service
After=kb-debounce.service
Wants=kb-debounce.service
```

`Wants=` is soft: the Touch Bar works without the filter, but when both are
installed the clone is guaranteed to exist first.

## Install

```bash
sudo ./features/debounce/install.sh
# or
sudo ./install.sh --only debounce
```

The installer:

1. Checks `python3-evdev` (installs `python3-evdev` / `python-evdev` through the
   distro package manager if needed).
2. Detects the Apple SPI keyboard name from `/proc/bus/input/devices`.
3. Installs the script and a generated system unit.
4. Enables and starts the unit.
5. Checks that a `(debounced)` clone appeared.

Configuration:

```bash
sudo VENDORA_KB_NAME='Apple SPI Keyboard' ./features/debounce/install.sh
sudo VENDORA_DEBOUNCE_MS=90 ./features/debounce/install.sh
```

## How it works

`kb-debounce.py`:

1. Finds an `evdev` device with enough key codes whose name matches the fragment.
2. Creates a `UInput` clone named `<original> (debounced)`.
3. `EVIOCGRAB`s the original device (exclusive).
4. Drops a key-down that arrives too soon after the previous key-up.
5. Re-emits accepted events through the clone.

Because the grab is exclusive, the original device stops delivering events to
everyone else. That is why the Touch Bar daemon watches the clone.

## Local changes

Our copy differs from upstream `master` (see
`third_party/kb-debounce/local-changes.patch`):

- Handle `SIGTERM` by raising `KeyboardInterrupt`, so `systemctl stop` returns
  promptly instead of waiting for the service timeout.
- Skip devices whose name contains `(debounced)`, so the filter cannot grab its
  own clone during a restart race.
- Lower the keyboard-detection cutoff from more than 100 key codes to more than
  50. The Apple SPI keyboard still qualifies, and the filter is less likely to
  miss keyboards on other machines.

## Verify

```bash
systemctl status kb-debounce
journalctl -u kb-debounce -n 50
grep -A3 'Apple SPI Keyboard' /proc/bus/input/devices
```

You should see both:

```
N: Name="Apple SPI Keyboard"
N: Name="Apple SPI Keyboard (debounced)"
```

Type quickly and confirm there are no duplicate characters. To see raw events:

```bash
sudo evtest
# select the (debounced) device
```

## Interaction with the Touch Bar

- Filter installed: the daemon reads `KEY_FN` from
  `Apple SPI Keyboard (debounced)`.
- Filter not installed: the daemon reads `KEY_FN` from `Apple SPI Keyboard`.

In both cases the daemon reads brightness/media keys from the strip's own input
node, not from the keyboard.

## Disable / uninstall

```bash
sudo systemctl disable --now kb-debounce
sudo ./features/debounce/install.sh --uninstall
```

After removal the original keyboard delivers events directly and the Touch Bar
daemon falls back to it. The Touch Bar does not need to be reinstalled.

## Caveats

- Only one process can grab the keyboard. Do not run another debounce/filter
  daemon at the same time.
- The filter adds a small latency (the threshold). 75 ms is a good starting
  point; raise it only if chatter persists.
- The filter needs access to `/dev/uinput`; running it as a system service
  avoids the usual `input` group setup.
- Upstream's installer creates a user service; this repository intentionally
  uses a system service for the Touch Bar dependency.
