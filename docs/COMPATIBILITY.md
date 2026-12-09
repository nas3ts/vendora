# Compatibility

## Reference machine

| Item | Value |
|---|---|
| Model | Apple MacBook Pro `MacBookPro14,3` (2017, 15-inch, Touch Bar) |
| Bridge chip | Apple T1 (iBridge, USB `05ac:8600`) |
| Audio codec | Cirrus Logic `CS8409/CS42L83` |
| Distribution | Fedora Linux 45 (KDE Plasma Desktop Edition) |
| Kernel | `7.3.8-300.fc45.x86_64` |
| Desktop | KDE Plasma 6.8.4, PipeWire + WirePlumber 0.5.19 |
| Secure Boot | Not supported on this machine |

## Status

Legend: ✅ working · ⚠️ partially verified / caveat · ❓ untested · ❌ broken

| Feature | State | Tested on | Details |
|---|---|---|---|
| Touch Bar display / modes | ✅ Working | reference | userspace hidraw daemon |
| Touch Bar Fn → F1–F12 | ✅ Working | reference | switches the bar and the keys |
| Touch Bar brightness keys | ✅ Working | reference | media keycodes from the strip |
| Plasma brightness OSD | ✅ Working | reference | relay + `/run/t1-touchbar-osd`; user-confirmed on Plasma |
| Keyboard debounce | ✅ Working | reference | optional system service |
| Speakers (CS8409) | ✅ Working | reference | DKMS module, audible test |
| Headphone jack | ❓ Untested | — | upstream driver has open jack/headset issues |
| Headphone microphone | ❓ Untested | — | not configured by this repo |
| Internal microphone | ⚠️ Capture path verified | reference | loopback works; real speech pending |
| s2idle suspend | ❓ Untested | reference | not thoroughly verified; do not rely on it |
| WiFi after resume | ❌ Broken | reference | observed failing in limited testing (`brcmfmac` D3cold → D0, `-19`) |
| s2idle as default | ❓ Untested | reference | `mem_sleep` currently `s2idle [deep]`; the suspend feature is unverified |
| Deep S3 | ❌ Hangs | reference | hangs at the `platform` stage |
| Camera / ALS | — Not in repo | — | T1 iBridge work, see upstream |

## What transfers to other Intel Macs

| Feature | Scope |
|---|---|
| Touch Bar | Apple **T1** Macs: 2016–2017 MacBook Pro with Touch Bar. T2 Macs (2018+) use a different architecture and are not covered. |
| Audio (CS8409) | Macs with the Cirrus CS8409/CS42L83 codec; the upstream driver targets several MacBook Pro/Air models. Kernel version must be supported by the driver. |
| Debounce | Any Linux laptop with an evdev keyboard; the default name is the Apple SPI keyboard, override with `VENDORA_KB_NAME`. |
| Microphone | Any machine where the CS8409 driver exposes the internal mic; the profile names are PipeWire/ALSA defaults. |
| Suspend | Any Linux machine; the `deep` warning is specific to this MacBook. |

## Detecting your hardware

```bash
# Model
cat /sys/class/dmi/id/product_name
sudo dmidecode -s system-product-name

# Kernel / distro
uname -r
cat /etc/os-release

# Codec
grep -H 'Codec:' /proc/asound/card*/codec#* 2>/dev/null

# T1 iBridge
lsusb | grep -i '05ac:8600'

# Touch Bar hidraw nodes
ls -l /dev/hidraw*

# Sleep states
cat /sys/power/mem_sleep
```

## Reporting results

If you test this on another model, include:

- `product_name`, kernel, distro, desktop.
- `lsusb` line for the T1, or a statement that there is none.
- Output of `grep Codec: /proc/asound/card*/codec#*`.
- Which feature you ran and the exact log lines on failure.

Open an issue at <https://github.com/nas3ts/vendora/issues>.
