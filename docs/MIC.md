# Microphone

The CS8409 codec exposes an internal microphone through the same card as the
speakers. Stock Fedora already contains the duplex profile; the missing part was
selecting it and setting the capture source.

This repository configures the **internal mic only**. It does not enable the
headphone microphone path.

## What gets configured

| Layer | Setting |
|---|---|
| PipeWire card profile | `output:analog-stereo+input:analog-stereo` (duplex) |
| PipeWire default source | the CS8409 `alsa_input.*` source |
| PipeWire source state | unmuted, 100 % |
| ALSA `Capture Source` | `Internal Mic` |
| ALSA `Internal Mic Capture Switch` | `on` |
| ALSA `Internal Mic Capture Volume` | `63` (maximum) |
| ALSA `Internal Mic Boost Volume` | `2` (20 dB) |

ALSA mixer names on the reference machine (card 0):

```
numid=1  name='Capture Source'                 -> Item #0 'Internal Mic'
numid=3  name='Internal Mic Capture Switch'    -> on,on
numid=2  name='Internal Mic Capture Volume'    -> 63,63
numid=4  name='Internal Mic Boost Volume'      -> 2,2
```

The external `Mic` control remains off; it is the headphone/line path.

## Install

```bash
sudo ./features/mic/install.sh
# or
sudo ./install.sh --only mic
```

Install audio first and reboot so the CS8409 card exists:

```bash
sudo ./features/audio/install.sh
sudo reboot
sudo ./features/mic/install.sh
```

The installer needs the desktop user's PipeWire session. It detects the user
from `SUDO_USER` / the login session, or accepts `VENDORA_USER`:

```bash
sudo VENDORA_USER=<your-username> ./features/mic/install.sh
```

## Verify

Record 3 seconds and play it back:

```bash
arecord -d 3 -f cd /tmp/vendora-mic-test.wav
aplay /tmp/vendora-mic-test.wav
```

Check the live source:

```bash
pactl list sources short
pactl get-default-source
amixer -c 0 cget numid=1
```

The default source should be the `alsa_input...analog-stereo` device, not the
monitor. `pavucontrol` → **Input Devices** should show the internal mic moving.

> **Status:** the capture path is verified with a loopback test. Recording real
> speech is the final confirmation and is still pending on the reference
> machine.

## Persistence

- ALSA mixer state is stored with `alsactl store` (the installer does this).
  Fedora restores it at boot through `alsa-state.service`.
- PipeWire/WirePlumber remembers the card profile and default source in the
  user's state directory:
  `~/.local/state/wireplumber/`.
- If your desktop resets the source after login, set it once in `pavucontrol` or
  run `pactl set-default-source <name>` again.

## Caveats

- **Internal mic only.** The headphone mic pass is upstream community work and is
  intentionally not configured here.
- **Boost.** 20 dB of boost can raise the noise floor. Lower `Internal Mic Boost
  Volume` to `1` or `0` if recordings are noisy.
- **Volume.** Capture volume 63 is maximum. If recordings clip, lower it.
- The dual-card layout means the HDMI card (card 1) is separate; ignore it for
  microphone work.

## Troubleshooting

### No input source appears

```bash
pactl list cards short
pactl list sources short
systemctl --user status wireplumber
```

- The analog card is missing → audio driver not loaded; see [AUDIO.md](AUDIO.md).
- No `alsa_input.*` source → switch the card to the duplex profile in
  `pavucontrol`, or re-run this feature.

### Source exists but is silent

```bash
amixer -c 0 cget numid=1     # Capture Source must be 'Internal Mic'
amixer -c 0 cget numid=3     # switch must be on
pactl get-source-mute @DEFAULT_SOURCE@
```

Also check that the application is not muted and is using the default source.

### PipeWire not reachable from the installer

The installer runs `pactl` as the desktop user, not as root. If it reports that
PipeWire is not reachable:

1. Log in to the graphical session.
2. Re-run with `VENDORA_USER=<name>`.
3. Confirm `echo $XDG_RUNTIME_DIR` points at `/run/user/<uid>` for that user.

### Capture works in `arecord` but not in an app

Apps may be pinned to a different source. Reset the default:

```bash
pactl set-default-source alsa_input.pci-0000_00_1f.3.analog-stereo
```

The exact name comes from `pactl list sources short`.

## Uninstall

```bash
sudo ./features/mic/install.sh --uninstall
```

This switches the card back to `output:analog-stereo` (speakers only). It does
not erase ALSA mixer state; use `pavucontrol` to change individual controls.
