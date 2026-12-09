# vendora

> **Disclaimer:** Most of the changes in this repository — code, installers,
> and documentation — were produced by an AI coding agent, with human
> direction, review, and testing on real hardware. Treat it accordingly:
> read before you run, and see the status matrix below for what was actually
> verified.

Linux fixes for Intel Macs, consolidated into one modular installer.

**Reference machine:** MacBook Pro `MacBookPro14,3` (2017, 15-inch, Touch Bar) running
**Fedora Linux 45 (KDE Plasma)** on kernel `7.3.8-300.fc45.x86_64`.

The name is **Ven**tura + Fe**dora**. The fixes are written to be portable to other
Intel Macs, but only the hardware above has been tested — see the status matrix.

> **The Touch Bar is driven entirely from userspace.**
> `t1-touchbar-daemon` is a Python 3 daemon that talks to the T1 iBridge over
> `hidraw` and `evdev`. There is **no kernel module and no DKMS** for the Touch Bar.

## Status

| Feature | State | Tested on | Notes |
|---|---|---|---|
| Touch Bar Fn → real F1–F12 | ✅ Working | MacBookPro14,3 / Fedora 45 / 7.3.8 | userspace; survives the debounce filter |
| Touch Bar brightness OSD | ✅ Working | same | root daemon publishes to `/run/t1-touchbar-osd`; Plasma relay mirrors it |
| Keyboard chatter debounce | ✅ Working | same | optional system service; Touch Bar works without it |
| Speakers (CS8409) | ✅ Working | same | out-of-tree DKMS module; audible test |
| Headphone jack | ❓ Untested | — | upstream community work; not verified here |
| Internal microphone | ⚠️ Capture path verified | same | loopback proves the path; real speech still unconfirmed |
| s2idle suspend/resume | ❓ Untested | same | Not thoroughly verified — do not rely on it; in limited testing `brcmfmac` failed to resume (`-19` from D3cold); see [docs/SUSPEND.md](docs/SUSPEND.md) |
| s2idle as the default | ❓ Untested | same | the suspend feature adds `mem_sleep_default=s2idle`; not applied or verified on the reference machine |
| Deep S3 | ❌ Broken | same | hangs at `platform`; do not use |
| Camera / ambient light sensor | — Not in this repo | — | T1 iBridge work; see attribution |

The full, more detailed matrix is in [docs/COMPATIBILITY.md](docs/COMPATIBILITY.md).

## Quick start

```bash
git clone https://github.com/nas3ts/vendora.git
cd vendora

sudo ./install.sh              # interactive menu
sudo ./install.sh --all -y     # all verified features, non-interactive (suspend excluded)
sudo ./install.sh --only touchbar,debounce
sudo ./install.sh --dry-run --all
```

Each feature can also be installed on its own:

```bash
sudo ./features/touchbar/install.sh
sudo ./features/audio/install.sh
sudo ./features/mic/install.sh
sudo ./features/suspend/install.sh
sudo ./features/debounce/install.sh
```

`sudo` is only an example — any root escalation works (`doas`, `pkexec`, etc.).

## What is in here

| Feature | What it does |
|---|---|
| `touchbar` | Userspace Touch Bar daemon, Fn keymap fix, Plasma brightness OSD, udev rules |
| `debounce` | Optional keyboard chatter filter (also creates the `(debounced)` clone the Touch Bar daemon prefers) |
| `audio` | Builds and installs `snd-hda-codec-cs8409` through DKMS, with the Fedora 7.3.6+ build fix |
| `mic` | Selects the duplex PipeWire profile and the internal mic capture source |
| `suspend` | Persists `s2idle` as the default sleep state — untested, do not rely on it (deep S3 hangs on this machine) |

## Safety

- Every installer **backs up** the file it replaces (`*.vendora-bak.<timestamp>`).
- `--dry-run` prints the commands without changing anything.
- `uninstall.sh` reverses each feature; the audio uninstall restores the in-kernel codec driver.
- Nothing here touches Secure Boot or signs modules. Secure Boot is disabled on the
  reference machine; on a Secure Boot machine you would need to sign the DKMS module
  yourself.
- **Do not set `mem_sleep=deep`.** It hangs this laptop.
- A kernel update triggers a DKMS rebuild of the audio module; keep `kernel-devel`
  installed for the running kernel.

## Repository layout

```
install.sh              interactive / flag-driven installer
uninstall.sh            wrapper for install.sh --uninstall
lib/common.sh           shared shell helpers
features/<name>/        one self-contained installer per fix
files/touchbar/         userspace daemon, OSD relay, units, udev rules, reviewable patches
third_party/            vendored upstream sources (see ATTRIBUTION.md)
docs/                   per-feature details, compatibility, Fedora notes, troubleshooting
```

## Documentation

- [docs/INDEX.md](docs/INDEX.md) — document map
- [docs/INSTALL.md](docs/INSTALL.md) — installation, flags, uninstall
- [docs/COMPATIBILITY.md](docs/COMPATIBILITY.md) — tested hardware and status
- [docs/TOUCHBAR.md](docs/TOUCHBAR.md) — daemon, Fn keymap, OSD, debounce interaction
- [docs/AUDIO.md](docs/AUDIO.md) — CS8409 DKMS module
- [docs/MIC.md](docs/MIC.md) — internal microphone
- [docs/SUSPEND.md](docs/SUSPEND.md) — s2idle, deep S3, WiFi caveat
- [docs/DEBOUNCE.md](docs/DEBOUNCE.md) — keyboard chatter filter
- [docs/FEDORA-SETUP.md](docs/FEDORA-SETUP.md) — Fedora 45 host notes
- [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) — common failures

## Attribution

This project stands on three upstreams:

- **[mythopoeic/macbookpro14-3-linux](https://github.com/mythopoeic/macbookpro14-3-linux)**
  — the Touch Bar daemon and the MacBookPro14,3 notes this repo started from.
  **No license is declared upstream**; see [ATTRIBUTION.md](ATTRIBUTION.md).
- **[davidjo/snd_hda_macbookpro](https://github.com/davidjo/snd_hda_macbookpro)**
  — the CS8409 audio driver (GPL-2.0). We apply the Fedora 7.3.6+ `jacktbl`
  build fix from upstream **PR #242 by merfanian** (still open/unmerged)
  locally as commit `69f2ecf`.
- **[markdborden/kb-debounce](https://github.com/markdborden/kb-debounce)**
  — the keyboard chatter filter (MIT).

Exact commits, the changes we made, and the licensing situation are documented in
[ATTRIBUTION.md](ATTRIBUTION.md).

## License

Our original work is released under **GPL-2.0**; see [LICENSE](LICENSE).
Vendored files remain under their upstream terms. The Touch Bar daemon has no
declared upstream license — see [ATTRIBUTION.md](ATTRIBUTION.md) before redistributing it.
