# AGENTS.md

Operating rules for agents and contributors working in this repository.

## What this repo is

A modular set of Linux fixes for Intel Macs, primarily the MacBook Pro
`MacBookPro14,3` on Fedora 45. The fixes were developed and verified on that
machine; see `docs/COMPATIBILITY.md`.

## Golden rules

1. **The Touch Bar is userspace-only.** It is a Python 3 daemon using `hidraw` +
   `evdev`. Do **not** add a kernel module, a DKMS package, a `rmmod`, or a
   blacklist for the Touch Bar. Do not resurrect `apple-ibridge` /
   `apple-touchbar` kernel modules for this feature.
2. **Never edit installed copies.** The source of truth is this repo:
   - `/usr/local/sbin/t1-touchbar-daemon` ← `files/touchbar/t1-touchbar-daemon.py`
   - `/etc/systemd/system/t1-touchbar.service` ← `files/touchbar/systemd/`
   - `/etc/udev/rules.d/*t1*` ← `files/touchbar/udev/`
   - `/usr/local/bin/kb-debounce.py` ← `third_party/kb-debounce/`
   - `/usr/src/snd_hda_macbookpro-0.1` ← `third_party/snd_hda_macbookpro/`

   Edit the repo, then reinstall. Never patch `/usr/local`, `/etc`, or `/usr/src`
   directly and leave the repo behind.
3. **Audio is the only out-of-tree kernel code.** It is `snd-hda-codec-cs8409`
   through DKMS. Keep the jacktbl fix (`HDA_JACKTBL_LIST`) working; it is what
   lets the driver build on 7.3.6+ kernels.
4. **Suspend is `s2idle`.** Deep S3 hangs the reference laptop. Do not default to
   `deep`, and do not add scripts that set it.
5. **Back up before overwriting.** `install.sh` and the feature installers use
   `backup_file`; new code must do the same. Never silently overwrite a file a
   user may have customized.
6. **No secrets, no machine-specific paths.** Do not commit tokens, passwords,
   private keys, hostnames, MAC addresses, or absolute paths under `/home/<user>`.
7. **Portable by default.** Distro-specific logic belongs behind
   `distro_family` / `have`. Fedora is the tested path, not the only path.

## On the reference machine

- Root actions are approved with `pkexec`; `sudo` prompts for a password. Agents
  should use `pkexec` when they need root.
- The machine has no Secure Boot. Do not assume module signing is configured.
- `mem_sleep` may show `s2idle [deep]`; `[deep]` is the boot default until the
  suspend feature is applied.

## Repo map

```
install.sh               interactive + flag installer; picks features
uninstall.sh             thin wrapper for install.sh --uninstall
lib/common.sh            logging, run/run_sh, distro detection, target_user, backups
features/touchbar/       daemon + OSD + udev + system/user units
features/debounce/       system-level keyboard filter
features/audio/          DKMS install of the vendored CS8409 driver
features/mic/            duplex profile + ALSA capture source
features/suspend/        persist mem_sleep_default=s2idle
files/touchbar/          installed artefacts and reviewable upstream patches
third_party/             vendored upstream source (see ATTRIBUTION.md)
docs/                    user and maintainer documentation
```

## Adding a feature

1. Create `features/<name>/install.sh` and make it source `../../lib/common.sh`.
2. Support `--uninstall`, `--dry-run`, `-y/--yes`, `-v/--verbose`, `-h/--help`.
3. Use `backup_file` + `install_file`; never write to system paths directly.
4. Add it to `FEATURES` and `feature_desc` in `install.sh`.
5. Add `docs/<NAME>.md`, link it from `docs/INDEX.md` and `README.md`.
6. Add a `CHANGELOG.md` entry under `[Unreleased]`.
7. If it uses third-party code, update `ATTRIBUTION.md` (upstream, license,
   pinned commit, our delta).

## Verification before commit

Run all of these:

```bash
bash -n install.sh uninstall.sh lib/common.sh \
        features/*/install.sh
python3 -m py_compile files/touchbar/t1-touchbar-daemon.py \
                       files/touchbar/t1-osd-relay.py \
                       third_party/kb-debounce/kb-debounce.py
systemd-analyze verify files/touchbar/systemd/t1-touchbar.service \
                       files/touchbar/systemd/t1-osd-relay.service 2>&1 || true
udevadm verify files/touchbar/udev/99-t1-touchbar.rules 2>&1 || true
git diff --check
```

`systemd-analyze` may warn about `kb-debounce.service` when the debounce feature
is not installed; that is expected. `udevadm verify` may warn on distributions
with older udev; also expected. On Fedora, `udevadm verify
files/touchbar/udev/39-usbmuxd.rules` fails with `Failed to resolve user
'usbmux'` because that override targets Debian/Ubuntu's `usbmux` user. The rule
is not installed on Fedora; do not "fix" it by changing the owner without
checking the Debian/Ubuntu packages.

## Commit style

- One logical change per commit.
- Prefixes: `feat:`, `fix:`, `docs:`, `chore:`, `refactor:`, `test:`.
- Describe user-visible behaviour, not just files changed.
- Keep `CHANGELOG.md` in sync.

## Attribution and licensing

- Do not relicense upstream code. Vendored trees keep their upstream `LICENSE`.
- The Touch Bar daemon upstream declares **no license**. Do not claim it is
  GPL-2.0; reproduce it with attribution and document the ambiguity in
  `ATTRIBUTION.md`.
- Our original scripts and documentation are GPL-2.0.
