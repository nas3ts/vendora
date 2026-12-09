# Changelog

All notable changes to this project are documented here.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- AI-assistance disclaimer at the top of the README.
- `--all` now installs verified features only; the untested `suspend`
  feature must be selected explicitly (with a warning).
- Internal microphone confirmed working (real speech); status upgraded in docs.
- Planned: `brcmfmac` resume workaround for s2idle.
- Planned: thoroughly verify s2idle suspend/resume (currently untested).

## [0.1.0] - 2026-12-09

Initial consolidation of the working MacBookPro14,3 fixes into one non-forked
repository with a modular installer.

### Added

- `install.sh` with an interactive menu, `--all`, `--only`, `--dry-run`,
  `--uninstall`, and `--verbose`.
- `features/touchbar/`: userspace Touch Bar daemon, Plasma OSD relay, udev
  rules, and system/user units.
- `features/debounce/`: optional keyboard chatter filter installed as a system
  service.
- `features/audio/`: DKMS build of the vendored CS8409 driver, including the
  Fedora 7.3.6+ linked-list `jacktbl` build fix.
- `features/mic/`: duplex PipeWire profile and internal-mic ALSA capture chain.
- `features/suspend/`: persists `mem_sleep_default=s2idle` on Fedora (grubby),
  Debian (`update-grub`), and GRUB-based Arch/Void.
- `docs/`: installation, compatibility, Touch Bar, audio, microphone, suspend,
  debounce, Fedora 45 notes, and troubleshooting.
- `ATTRIBUTION.md` documenting all three upstreams, their licenses, pinned
  commits, and our changes.
- `AGENTS.md` with repository rules and verification steps.

### Changed

- Touch Bar daemon watches both the real `Apple SPI Keyboard` and the
  `Apple SPI Keyboard (debounced)` clone, and reads `KEY_FN` from either.
- Fn key discovery keys on the HID scancode (usage page `0x07`), making keymap
  retargeting idempotent.
- `FnKeymap` restores the startup keymap on exit instead of assuming F1–F12 is
  the natural default.
- Touch Bar unit writes the OSD state file under `/run` via
  `ReadWritePaths=/run`.
- Debounce filter handles `SIGTERM` cleanly and skips its own
  `(debounced)` clone when looking for the keyboard.

### Verified

- Fn switches the Touch Bar to F1–F12 and the keys emit real F1–F12.
- Touch Bar service starts from udev and survives the debounce filter.
- CS8409 speakers produce audio on Fedora 45 / kernel 7.3.8.
- Internal mic capture path works via a loopback test.

### Known issues

- Suspend/resume is not thoroughly tested — do not rely on it. In limited
  testing `brcmfmac` failed to resume with
  `Unable to change power state from D3cold to D0, device inaccessible (-19)`.
- Deep S3 hangs at the `platform` stage. Do not use it.
- Real-speech microphone capture still needs a final confirmation.
- The headphone microphone path is not configured.
