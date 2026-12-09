# Attribution

`vendora` is a consolidation of work from three upstream projects, plus local
changes made on a MacBookPro14,3 running Fedora 45.

Our original glue code, installers, and documentation are GPL-2.0 (see
`LICENSE`). Vendored code remains under its upstream terms.

## Summary

| Component | Upstream | Upstream license | Pinned reference | Our changes |
|---|---|---|---|---|
| Touch Bar daemon, OSD, units, udev rules | [mythopoeic/macbookpro14-3-linux](https://github.com/mythopoeic/macbookpro14-3-linux) | **None declared** | `5b507f5` | OSD relay, Fn keymap, debounce-clone handling, `/run` write fix |
| CS8409 audio driver | [davidjo/snd_hda_macbookpro](https://github.com/davidjo/snd_hda_macbookpro) | GPL-2.0 | `1931615` | Fedora 7.3.6+ linked-list `jacktbl` build fix (local commit `69f2ecf`, applying upstream PR #242 by merfanian; PR still open) |
| Keyboard debounce | [markdborden/kb-debounce](https://github.com/markdborden/kb-debounce) | MIT | upstream `master` as of 2026-12-09 | `SIGTERM` handling, skip own `(debounced)` clone, lower keyboard key-count cutoff |

## Touch Bar

**Upstream:** `mythopoeic/macbookpro14-3-linux`
**Base commit:** `5b507f5` ("Ubuntu on a MacBookPro14,3: notes, configs and kernel patches")
**License:** no `LICENSE` file and no license field on the repository as of 2026-12-09.

The daemon (`t1-touchbar-daemon.py`), the original systemd unit, and the udev
rules come from that project. We extended the daemon in two commits:

- `413ba95` — optional Plasma OSD (`t1-osd-relay.py`, user unit).
- `20362b2` — Fn switching through the debounce filter, idempotent HID-scancode
  keymap discovery, keymap restore on exit, and `ReadWritePaths=/run`.

Reviewable diffs are kept in:

- `files/touchbar/patches/0001-plasma-osd.patch`
- `files/touchbar/patches/0002-fn-keymap-and-debounce.patch`

The packaged `files/touchbar/udev/39-usbmuxd.rules` is the upstream
Debian/Ubuntu-oriented override. Fedora 45's stock
`/usr/lib/udev/rules.d/39-usbmuxd.rules` already keeps `05ac:8600` configured, so
the installer does **not** deploy the override there.

### Licensing note

Because upstream declares no license, we **do not relicense** the Touch Bar
daemon or claim it is GPL-2.0. It is reproduced here with attribution for
convenience. If you redistribute this repository, treat the Touch Bar daemon as
"all rights reserved by its original authors" until the upstream project adds a
license. If the upstream author asks for removal, remove
`files/touchbar/t1-touchbar-daemon.py` and fetch it from upstream at install time
instead.

## Audio

**Upstream:** `davidjo/snd_hda_macbookpro`
**Vendored commit:** `1931615` ("NOTA BENE — MAJOR CHANGE…")
**License:** GPL-2.0 (`third_party/snd_hda_macbookpro/LICENSE`).
**Local commit:** `69f2ecf` — *Build fix: support 7.3.6+ linked-list jacktbl on
Fedora 45*. This applies upstream **PR #242 by merfanian** ("Fix build on kernels
where `hda_codec->jacktbl` is a linked list (e.g. 7.3.6)", opened 2026-12-01),
which was still open/unmerged when this tree was vendored. The hunks are
identical to the PR's; credit for the fix belongs to its author. Once the PR
merges upstream, the local commit can be dropped.

Fedora 45 ships kernel 7.3.8 with a backport that changes
`hda_codec->jacktbl` from `struct snd_array` to a linked list
(`jacktbl`, `jacktbl_last`, `jacktbl_used`). The build fix detects the kernel
header layout at compile time (`HDA_JACKTBL_LIST`) and adapts the copied
jack-table helpers. It is already applied in the vendored tree and is also kept
as a patch in `features/audio/patch-jacktbl-linked-list.patch` for
reference; the original is [PR #242](https://github.com/davidjo/snd_hda_macbookpro/pull/242) by merfanian.

The vendored tree omits upstream's `tests/` directory (about 29 MB of WAV files)
and `.git`.

## Keyboard debounce

**Upstream:** `markdborden/kb-debounce`
**License:** MIT (`third_party/kb-debounce/LICENSE`).
**Upstream source:** `third_party/kb-debounce/kb-debounce.py` is the locally
modified version currently installed on the reference machine.
**Our changes:** `third_party/kb-debounce/local-changes.patch`

Changes:

- Handle `SIGTERM` cleanly so `systemctl stop` does not wait for the timeout.
- Skip devices whose name contains `(debounced)`, so the filter cannot grab its
  own virtual clone.
- Lower the keyboard detection cutoff from 100+ key codes to 50+, which still
  selects the Apple SPI keyboard but is less brittle on other machines.

## Not included

The upstream `mythopoeic/macbookpro14-3-linux` repository also contains T1
kernel patches, dock/GPU/fan configuration, and other MacBook notes. Those were
**not** applied to the reference machine and are not vendored here. Use the
upstream repository for that work.

## Trademarks

Apple, MacBook, MacBook Pro, Touch Bar, and macOS are trademarks of Apple Inc.
This project is not affiliated with or endorsed by Apple.
