# Installation

## Requirements

- An Intel Mac with a supported component (see [COMPATIBILITY.md](COMPATIBILITY.md)).
- A Linux distribution with systemd and udev.
- Root access (`sudo`, `doas`, `pkexec`, …).
- `bash`, `python3`, `systemd`, `udev` for the Touch Bar feature.
- `python3-evdev` for the debounce feature.
- `dkms`, `gcc`, `make`, `patch`, and headers for the running kernel for audio.
- `alsa-utils` and PipeWire/WirePlumber for the microphone feature.

The installers detect the distribution family and only prompt for packages when
something is missing.

## Interactive install

```bash
git clone https://github.com/nas3ts/vendora.git
cd vendora
sudo ./install.sh
```

```
  1) debounce   Keyboard chatter filter (optional; also feeds KEY_FN to the Touch Bar daemon)
  2) touchbar   Userspace Touch Bar daemon + Fn keys + Plasma brightness OSD
  3) audio      CS8409 speakers via the snd_hda_macbookpro DKMS module
  4) mic        Internal microphone capture (duplex profile + ALSA capture source)
  5) suspend    Persist s2idle as the default sleep state (untested; deep S3 hangs here) [untested — explicit selection only]

  a) all verified features (suspend excluded; select it by number/name explicitly)
  q) quit
```

Enter numbers and/or names, comma-separated (`1,2` or `touchbar,audio`).

## Non-interactive install

```bash
sudo ./install.sh --all -y
sudo ./install.sh --only touchbar,debounce
sudo ./install.sh --only audio -y
sudo ./install.sh --dry-run --all
```

| Flag | Meaning |
|---|---|
| `-a`, `--all` | Select every verified feature (suspend excluded; use `--only suspend`) |
| `-o`, `--only LIST` | Comma-separated feature names |
| `-u`, `--uninstall` | Uninstall mode |
| `-n`, `--dry-run` | Print commands, change nothing |
| `-y`, `--yes` | Assume yes for prompts |
| `-v`, `--verbose` | Echo every command |
| `-l`, `--list` | List features |
| `-h`, `--help` | Usage |

Unverified features are opt-in: `suspend` (s2idle) is not included in
`--all` or the menu's `a` option. Select it explicitly with `--only suspend`
or by number/name; the installer warns when you do, because suspend/resume
has not been thoroughly tested.

## Feature-by-feature

Each feature is a standalone script. They can be run directly:

```bash
sudo ./features/touchbar/install.sh
sudo ./features/debounce/install.sh
sudo ./features/audio/install.sh
sudo ./features/mic/install.sh
sudo ./features/suspend/install.sh
```

They all accept `--uninstall`, `--dry-run`, `-y`, `-v`, and `-h`.

### Environment variables

| Variable | Used by | Default |
|---|---|---|
| `VENDORA_USER` | touchbar, mic | detected from `SUDO_USER` / login session |
| `VENDORA_KB_NAME` | debounce | `Apple SPI Keyboard` |
| `VENDORA_DEBOUNCE_MS` | debounce | `75` |
| `VENDORA_LOG` | all | `/var/log/vendora-install.log` |

Example:

```bash
sudo VENDORA_USER=<your-username> ./features/touchbar/install.sh
sudo VENDORA_DEBOUNCE_MS=90 ./features/debounce/install.sh
```

## Order

The installer always applies features in this order:

1. `debounce`
2. `touchbar`
3. `audio`
4. `mic`
5. `suspend`

The Touch Bar unit has `Wants=kb-debounce.service`, so installing the filter
first avoids a restart race. Audio is independent; the microphone feature needs
the CS8409 codec to exist, so install audio first (and reboot) before mic on a
fresh system.

## Dry run

```bash
sudo ./install.sh --dry-run --all
```

`--dry-run` is deliberately honest: it prints the commands it would run, and it
still performs harmless read-only queries (for example, listing PipeWire cards)
so the output reflects the real machine.

## Backups

Before replacing an existing file, every installer writes:

```
<path>.vendora-bak.<YYYYmmdd-HHMMSS>
```

Examples:

```
/etc/systemd/system/t1-touchbar.service.vendora-bak.20261209-210000
/etc/udev/rules.d/99-t1-touchbar.rules.vendora-bak.20261209-210000
/usr/src/snd_hda_macbookpro-0.1.vendora-bak.20261209-210000
```

Uninstall does **not** automatically restore the newest backup; copy it back if
you customized a file and want it returned.

## Logs

The root installer writes `/var/log/vendora-install.log`. Override with
`VENDORA_LOG=/tmp/vendora.log`.

Service logs:

```bash
journalctl -u t1-touchbar -f
journalctl -u kb-debounce -f
journalctl --user -u t1-osd-relay -f
journalctl -b -k | grep -iE 'brcmfmac|cs8409|hda'
```

## Verify after install

```bash
systemctl status t1-touchbar
systemctl status kb-debounce
journalctl --user -u t1-osd-relay -n 20
dkms status
cat /sys/power/mem_sleep
pactl list cards short
```

## Uninstall

```bash
sudo ./uninstall.sh              # interactive
sudo ./install.sh --uninstall --all
sudo ./install.sh --uninstall --only touchbar
sudo ./features/audio/install.sh --uninstall
```

The audio uninstall runs `dkms remove` and restores the in-kernel codec driver.
A reboot is the cleanest way to return to it.

## Re-running

The installers are idempotent:

- Files are installed with `install -D` (overwrite, but backed up).
- The debounce unit is regenerated from the detected keyboard name.
- The audio source is re-staged and DKMS is re-run.
- The kernel command line is only changed if the argument is absent.

## Secure Boot

Secure Boot is disabled on the reference machine. If you use it, the DKMS audio
module must be signed and enrolled before it will load. The installer does not
handle MOK enrollment.

## Safety notes

- Touch Bar: userspace only; no kernel module is loaded or unloaded.
- Audio: the only out-of-tree kernel code in this repo.
- Suspend: `s2idle` only, and it is untested — do not rely on it. Deep S3
  hangs this laptop.
- Never reboot immediately after `--dry-run` and assume it applied; check the
  log.
