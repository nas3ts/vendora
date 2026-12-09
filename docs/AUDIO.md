# Audio (CS8409)

The reference MacBookPro14,3 uses a **Cirrus Logic CS8409/CS42L83** codec. Stock
Linux support is incomplete for this machine, so speakers require an
out-of-tree driver.

This is the **only kernel code** in this repository.

## Components

| Item | Value |
|---|---|
| Upstream | [davidjo/snd_hda_macbookpro](https://github.com/davidjo/snd_hda_macbookpro) (GPL-2.0) |
| Vendored commit | `1931615` |
| Build fix | `69f2ecf` — linked-list `jacktbl` fix for Fedora 45, applying upstream PR #242 by merfanian (still open) |
| Source staged at | `/usr/src/snd_hda_macbookpro-0.1` |
| DKMS package | `snd_hda_macbookpro/0.1` |
| Module | `snd-hda-codec-cs8409` |
| Installed module path | `/lib/modules/<kernel>/extra/snd-hda-codec-cs8409.ko.xz` |

`dkms.conf` sets `DEST_MODULE_LOCATION[0]="/kernel/extra"`, which is why the
module lands in `extra/` rather than `updates/dkms/` on Fedora.

## Install

```bash
sudo ./features/audio/install.sh
# or
sudo ./install.sh --only audio
```

Requirements:

- `dkms`, `gcc`, `make`, `patch`
- headers/build tree for the **running** kernel:
  `/lib/modules/$(uname -r)/build/Makefile`
- `xz`

Fedora packages:

```bash
sudo dnf install gcc make patch dkms kernel-devel kernel-headers xz
```

The installer stages the vendored source, confirms the `HDA_JACKTBL_LIST` fix is
present, and runs upstream's `install.cirrus.driver.sh -i`, which calls
`dkms install`.

## The Fedora 7.3.6+ build fix

Fedora 45 ships kernel 7.3.8 with a backport that changed
`hda_codec->jacktbl` from `struct snd_array` to a linked list:

```
jacktbl
jacktbl_last
jacktbl_used
```

The driver copies jack-table helpers from the kernel headers and would not
compile against the new layout. The fix detects the layout at build time:

```make
hda_jacktbl_list := $(shell grep -qs jacktbl_last $(srctree)/include/sound/hda_codec.h && echo y)
ifeq ($(hda_jacktbl_list),y)
ccflags-y += -DHDA_JACKTBL_LIST
endif
```

and adapts the copied helpers in `patch_cirrus/cirrus_apple.h`.

The vendored tree already contains the fix. The standalone patch is kept in
`features/audio/patch-jacktbl-linked-list.patch` for reference.

## Verify

```bash
dkms status
modinfo snd-hda-codec-cs8409 | grep -E 'filename|version|srcversion'
pactl list cards short
speaker-test -c 2 -t sine -l 1
```

Expected:

- `dkms status` shows `snd_hda_macbookpro/0.1, <kernel>, x86_64: installed`.
- `modinfo` points at `.../extra/snd-hda-codec-cs8409.ko.xz`.
- The analog card is present and the speakers play.

A reboot is the cleanest way to load the new module. Reloading the codec module
while audio is in use can disrupt applications.

## Kernel updates

DKMS rebuilds automatically for each new kernel **if** the matching
`kernel-devel` is installed. Keep it installed:

```bash
sudo dnf install kernel-devel
```

If a new kernel boots without sound:

```bash
dkms status
sudo dkms autoinstall
modinfo snd-hda-codec-cs8409
```

## Uninstall

```bash
sudo ./features/audio/install.sh --uninstall
```

This runs `install.cirrus.driver.sh -r`, which calls `dkms remove` and restores
the in-kernel module, then removes `/usr/src/snd_hda_macbookpro-0.1` and runs
`depmod -a`. Reboot to return to the stock codec driver.

## Troubleshooting

### DKMS build fails at `jacktbl`

The kernel headers do not match what the fix detects. Check:

```bash
grep -n 'jacktbl' /lib/modules/$(uname -r)/build/include/sound/hda_codec.h | head
```

If the header uses a different layout again, the detection and helper copies
need updating.

### Module installs but does not load

```bash
modinfo snd-hda-codec-cs8409
dmesg | grep -iE 'cs8409|hda'
```

- Secure Boot enabled → the module must be signed and enrolled (MOK). This is
  not handled by the installer.
- `modprobe snd-hda-codec-cs8409` may succeed even if the codec is not matched;
  check `dmesg` for probe errors.

### No sound after a kernel update

`dkms autoinstall`, then reboot. Confirm the running kernel matches the DKMS
entry in `dkms status`.

### Sound works but the jack is wrong

Jack detection and headset microphone support are known open areas upstream. This
repository does not patch them. Check upstream issues before changing the driver.

### Suspend

The audio driver participates in suspend/resume. A resume patch was investigated
but is not included; see [SUSPEND.md](SUSPEND.md) for the current state.

## Attribution

See [../ATTRIBUTION.md](../ATTRIBUTION.md). The driver is GPL-2.0; its license is
kept at `third_party/snd_hda_macbookpro/LICENSE`.
