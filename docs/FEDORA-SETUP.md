# Fedora 45 host notes

These are the Fedora-specific details that matter for this repository on the
reference machine. They are notes, not a full Fedora installation guide.

## Reference system

| Item | Value |
|---|---|
| Edition | Fedora Linux 45 (KDE Plasma Desktop Edition) |
| Kernel | `7.3.8-300.fc45.x86_64` |
| Desktop | KDE Plasma 6.8.4 |
| Audio server | PipeWire + WirePlumber 0.5.19 |
| Bootloader | GRUB 2 with BLS (`GRUB_ENABLE_BLSCFG=true`) |
| Secure Boot | Not supported/enabled |

## Package list

Install what the features need:

```bash
# Touch Bar
sudo dnf install python3 systemd

# Debounce (optional)
sudo dnf install python3-evdev

# Audio (DKMS)
sudo dnf install gcc make patch dkms kernel-devel kernel-headers xz

# Microphone / OSD
sudo dnf install alsa-utils dbus-tools
```

`dbus-tools` provides `dbus-send`, which the Plasma OSD relay uses.

## Kernel command line

The reference kernel currently boots with:

```
BOOT_IMAGE=(hd0,gpt3)/vmlinuz-7.3.8-300.fc45.x86_64 \
  root=UUID=... ro rootflags=subvol=root rhgb quiet
```

`fedora` with BLS reads `/etc/kernel/cmdline` for new kernels. The suspend
feature updates it, `/etc/default/grub`, and existing entries through `grubby`.

## DKMS details

The audio module is built by DKMS:

```
$ dkms status
snd_hda_macbookpro/0.1, 7.3.8-300.fc45.x86_64, x86_64: installed (Original modules exist)
```

The module lands in `extra/` because of `DEST_MODULE_LOCATION[0]="/kernel/extra"`
in `dkms.conf`:

```
/lib/modules/7.3.8-300.fc45.x86_64/extra/snd-hda-codec-cs8409.ko.xz
```

DKMS signs modules with its own key on this machine (`modinfo -F signer` reports
`DKMS module signing key`), but Secure Boot is off, so no MOK enrollment was
needed.

After a kernel update:

```bash
sudo dkms autoinstall
```

Keep `kernel-devel` installed, or DKMS cannot build the module for the new
kernel.

## Audio stack

- PipeWire and WirePlumber are stock; no custom service drop-in is required for
  the features here.
- The CS8409 card is `alsa_card.pci-0000_00_1f.3` on the reference machine.
- The HDMI card (`alsa_card.pci-0000_01_00.1`) is separate and normally `off`.
- The duplex profile is `output:analog-stereo+input:analog-stereo`.

If every audio device disappears, check WirePlumber before touching the driver:

```bash
systemctl --user is-active wireplumber
```

## Touch Bar stack

- No kernel module is involved. Confirm with `lsmod | grep -i apple`; only
  unrelated Apple modules (`applespi`, `applesmc`, `apple_gmux`,
  `apple_mfi_fastcharge`) are present.
- The T1 is `05ac:8600`; recovery/DFU is `05ac:1281`.
- Fedora's stock `/usr/lib/udev/rules.d/39-usbmuxd.rules` already special-cases
  the T1 (`5ac/8600 -> bConfigurationValue=1`), so the Debian/Ubuntu-oriented
  override is **not** installed here. Check it with
  `grep -n '8600' /usr/lib/udev/rules.d/39-usbmuxd.rules`.
- The Touch Bar service is `t1-touchbar.service`; the per-user OSD is
  `t1-osd-relay.service`.

## Not covered

The upstream `mythopoeic/macbookpro14-3-linux` project also documents T1 kernel
patches, dock/GPU behaviour, fan control, and other MacBook fixes. Those were not
applied to the reference machine and are not part of this repository. Use the
upstream project for that work.

## Firmware

No extra firmware or proprietary download step was needed for the features in
this repository. WiFi and Bluetooth use the stock Fedora firmware; the `brcmfmac`
resume bug is a driver/firmware power-management issue, not a missing firmware
file.
