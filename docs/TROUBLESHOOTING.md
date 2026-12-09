# Troubleshooting

Start with the general state dump, then jump to the failing feature.

## Collect state first

```bash
uname -a
cat /etc/os-release
cat /sys/class/dmi/id/product_name
cat /sys/power/mem_sleep
cat /proc/cmdline

systemctl status t1-touchbar --no-pager
systemctl status kb-debounce --no-pager
systemctl --user status t1-osd-relay --no-pager

journalctl -u t1-touchbar -n 100 --no-pager
journalctl -u kb-debounce -n 100 --no-pager
journalctl --user -u t1-osd-relay -n 100 --no-pager
journalctl -b -k | grep -iE 'brcmfmac|cs8409|hda|PM:' | tail -100

dkms status
lsusb | grep -i '05ac'
ls -l /dev/hidraw* /dev/uinput 2>&1
pactl list cards short
pactl list sources short
```

## Touch Bar is dark

1. Is the service running?

   ```bash
   systemctl status t1-touchbar
   journalctl -u t1-touchbar -n 80
   ```

2. Does the T1 have interfaces and hidraw nodes?

   ```bash
   lsusb -t
   ls -l /dev/hidraw*
   ```

   No hidraw nodes almost always means usbmuxd confiscated the device. Check
   the stock rule and any override:

   ```bash
   grep -n '8600' /usr/lib/udev/rules.d/39-usbmuxd.rules 2>/dev/null
   grep -n '8600' /etc/udev/rules.d/39-usbmuxd.rules 2>/dev/null
   journalctl -u usbmuxd -n 50
   ```

   Fedora 45 already keeps `05ac:8600` configured. Debian/Ubuntu need the
   `39-usbmuxd.rules` override installed by the Touch Bar feature.

   Reinstall the Touch Bar feature, then replug or reboot.

3. Is another process holding the hidraw node?

   ```bash
   sudo fuser -v /dev/hidraw*
   ```

4. Start the daemon manually to see its log:

   ```bash
   sudo /usr/local/sbin/t1-touchbar-daemon --base-mode spcl --fn-mode fn \
       --idle-timeout 60 --dim-timeout 60 --osd --debug
   ```

## Fn does not switch to F1–F12

- Confirm the daemon sees the keyboard:

  ```bash
  grep -A4 'Apple SPI Keyboard' /proc/bus/input/devices
  ```

  With debounce installed there should be **two** entries: the real keyboard and
  `(debounced)`.

- Watch the log while pressing Fn:

  ```bash
  journalctl -fu t1-touchbar | grep -E 'fn |mode'
  ```

  Expect `fn down` / `fn up` and `mode ->`.

- Confirm the keycodes with `sudo evtest` on the `(debounced)` device (if
  present) or the real keyboard. Fn+1 should produce `KEY_F1`.

- If the log shows `fn down` but no `mode ->`, the hidraw write failed; check
  the daemon's full log and that the service is running as root.

## OSD does not appear

1. Does the state file exist and change?

   ```bash
   watch -n 0.5 cat /run/t1-touchbar-osd
   ```

2. If it does not, the daemon is not publishing. Check the unit has:

   ```ini
   ReadWritePaths=/run
   ```

   and that it runs with `--osd`.

3. If the file changes but no OSD shows:

   ```bash
   journalctl --user -u t1-osd-relay -n 50
   command -v dbus-send
   ```

   The relay uses `dbus-send --session --dest=org.kde.plasmashell`. It is KDE
   Plasma-specific.

4. The relay may not be installed for your user. Reinstall with:

   ```bash
   sudo VENDORA_USER="$USER" ./features/touchbar/install.sh
   systemctl --user enable --now t1-osd-relay
   ```

## Debounce filter does nothing

- Is `python3-evdev` importable?

  ```bash
  python3 -c 'import evdev; print("ok")'
  ```

- Is the service running and did it find the keyboard?

  ```bash
  systemctl status kb-debounce
  journalctl -u kb-debounce -n 50
  ```

- Does the clone exist?

  ```bash
  grep -A3 'debounced' /proc/bus/input/devices
  ```

- If the keyboard name differs on your model, reinstall with the right fragment:

  ```bash
  sudo VENDORA_KB_NAME='Your Keyboard Name' ./features/debounce/install.sh
  ```

## Audio: no speakers

```bash
dkms status
modinfo snd-hda-codec-cs8409 | grep filename
dmesg | grep -iE 'cs8409|hda'
pactl list cards short
```

- No DKMS entry → the build did not finish. Re-run the audio installer and read
  its output.
- Module missing from `modinfo` → `sudo dkms autoinstall`, then reboot.
- Card present but profile is `off` → select the analog profile:

  ```bash
  pactl set-card-profile alsa_card.pci-0000_00_1f.3 output:analog-stereo+input:analog-stereo
  ```

- Secure Boot enabled → the DKMS module is unsigned/unenrolled. Sign and enroll
  it (MOK), or disable Secure Boot.

### Build failure after a kernel update

```bash
sudo dnf install "kernel-devel-$(uname -r)"
sudo dkms autoinstall
dkms status
```

The DKMS build needs the headers for the **running** kernel.

### `jacktbl` compile error

Fedora's kernel headers changed `hda_codec->jacktbl` to a linked list. Confirm the
vendored fix is staged:

```bash
grep -n HDA_JACKTBL_LIST /usr/src/snd_hda_macbookpro-0.1/makefiles/Makefile_cirrus
```

Re-run the audio installer to re-stage it.

## Microphone is silent

```bash
amixer -c 0 cget numid=1     # Capture Source = Internal Mic
amixer -c 0 cget numid=3     # Internal Mic Capture Switch = on
pactl get-default-source
pactl get-source-mute @DEFAULT_SOURCE@
```

- Wrong default source → `pactl set-default-source <alsa_input...>`.
- Muted source → `pactl set-source-mute @DEFAULT_SOURCE@ 0`.
- Card profile is output-only → select the duplex profile.
- PipeWire/WirePlumber not running for your user:

  ```bash
  systemctl --user status wireplumber
  ```

- Test outside apps:

  ```bash
  arecord -d 3 -f cd /tmp/t.wav && aplay /tmp/t.wav
  ```

If the loopback plays but speech is not picked up, check the mic hole for debris
and lower the boost (`Internal Mic Boost Volume`) if the signal is clipping.

## Suspend hangs or WiFi is gone

- Deep S3 hangs. Make sure the kernel command line does **not** contain
  `mem_sleep=deep`.
- Check the active state:

  ```bash
  cat /sys/power/mem_sleep
  cat /proc/cmdline
  ```

- WiFi failure on resume:

  ```bash
  journalctl -b -k | grep -i brcmfmac
  ```

  A `D3cold to D0 ... -19` error is the known `brcmfmac` issue. Try:

  ```bash
  sudo modprobe -r brcmfmac && sudo modprobe brcmfmac
  ```

  It is not fixed automatically by this repository.

- If suspend hangs at `platform`, power-cycle and select `s2idle` rather
  than `deep` (s2idle itself is untested — see `docs/SUSPEND.md`).

## Nothing works after a kernel update

1. Did the kernel change? `uname -r`.
2. Did DKMS rebuild? `dkms status`.
3. Is the Touch Bar service running? `systemctl status t1-touchbar`.
4. Is usbmuxd holding the T1? `ls /dev/hidraw*`.
5. Reboot once, then re-run the feature installers if needed.

## How to roll back

- Touch Bar: `sudo ./features/touchbar/install.sh --uninstall`
- Debounce: `sudo ./features/debounce/install.sh --uninstall`
- Audio: `sudo ./features/audio/install.sh --uninstall`, then reboot
- Mic: `sudo ./features/mic/install.sh --uninstall`
- Suspend: `sudo ./features/suspend/install.sh --uninstall`

File-level backups are named `*.vendora-bak.<timestamp>` next to the original.

## Reporting a bug

Include the state dump above, the model name, the exact command that failed, and
the relevant log lines. Open an issue at:
<https://github.com/nas3ts/vendora/issues>
