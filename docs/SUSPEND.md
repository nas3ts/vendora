# Suspend

## The short version

- **`s2idle` is the only candidate** (deep hangs), but suspend/resume under
  it **has not been thoroughly tested and may not work reliably**. Do not
  depend on it.
- **Do not use `deep` (S3).** It hangs at the `platform` stage.
- `s2idle` is not the boot default: `/sys/power/mem_sleep` reads
  `s2idle [deep]`, and no persistence has been applied or verified.
- In the limited resume testing done, **WiFi (`brcmfmac`) failed to come
  back** (`-19` from `D3cold`).

## Install

```bash
sudo ./features/suspend/install.sh
# or
sudo ./install.sh --only suspend
```

The installer adds:

```
mem_sleep_default=s2idle
```

to the kernel command line and applies `s2idle` to the running kernel.

## How persistence works on Fedora

Fedora 45 uses Boot Loader Specification entries. The persistent source for new
kernels is `/etc/kernel/cmdline`; the installer updates it **and**
`/etc/default/grub`, then updates existing entries with:

```bash
sudo grubby --update-kernel=ALL --args="mem_sleep_default=s2idle"
```

On Debian it edits `/etc/default/grub` and runs `update-grub`. On GRUB-based
Arch/Void it runs `grub-mkconfig -o /boot/grub/grub.cfg`. On unknown bootloaders
it warns and leaves the manual step to you.

## Verify

```bash
cat /sys/power/mem_sleep
# s2idle [deep]        <- s2idle is available but deep is still the default

cat /proc/cmdline
# ... mem_sleep_default=s2idle ...

grubby --info=ALL | grep mem_sleep_default
```

After a reboot the brackets should move:

```
[s2idle] deep
```

## Test suspend safely

The kernel's `pm_test` facility lets you test suspend stages without a full
sleep. `devices` was verified to pass on the reference machine:

```bash
cat /sys/power/pm_test          # none
echo devices | sudo tee /sys/power/pm_test
echo mem | sudo tee /sys/power/state
# the machine freezes briefly and returns
echo none | sudo tee /sys/power/pm_test
```

Do not test `platform` on deep S3 without saving work: it is the stage that
hangs.

A real test:

```bash
sudo systemctl suspend
# wake with the power button
dmesg | tail -50
```

## Known issue: WiFi after resume

In limited resume testing, `brcmfmac` logged:

```
brcmfmac: brcmf_pcie_pm_enter: Unable to change power state from D3cold to D0, device inaccessible
brcmfmac: ... -19
```

The result is no WiFi until reboot. This is a driver/firmware power-management
issue, not a suspend configuration issue. It is not fixed by this repository.

Possible mitigations (not automated, test on your machine):

- Reload the driver after resume: `sudo modprobe -r brcmfmac && sudo modprobe brcmfmac`.
- Disable runtime PM for the device.
- Check for a newer kernel/firmware; the bug is tracked upstream.

## Known issue: deep S3

Deep S3 hangs at the `platform` stage. The machine does not resume. `mem_sleep`
may still list `deep` as an option; ignore it.

If you accidentally set `mem_sleep=deep`, remove it from the kernel command line
before rebooting.

## Logs

```bash
journalctl -b -k | grep -iE 'PM:|suspend|resume|brcmfmac'
dmesg | grep -iE 'D3cold|brcmfmac|cs8409'
cat /sys/power/mem_sleep
```

## Uninstall

```bash
sudo ./features/suspend/install.sh --uninstall
```

This removes `mem_sleep_default=s2idle` and updates the boot entries. It does not
force `deep`; leaving the runtime value alone is safer.

## Reference results

| Test | Result |
|---|---|
| `pm_test=devices` + `echo mem` | passes |
| `pm_test=platform` / deep S3 | hangs |
| `s2idle` suspend + resume | not thoroughly tested |
| WiFi after `s2idle` resume | failed with `-19` in limited testing |
| `s2idle` persisted across reboot | not applied; feature unverified |
