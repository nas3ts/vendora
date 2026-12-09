#!/usr/bin/env bash
# CS8409 speakers via the snd_hda_macbookpro DKMS module.
#
# The driver source is vendored under third_party/snd_hda_macbookpro (GPL-2.0)
# at upstream commit 1931615 plus the Fedora 7.3.6+ jacktbl fix from upstream
# PR #242 by merfanian (applied locally as 69f2ecf; PR still open). DKMS
# rebuilds it for every installed kernel.

set -euo pipefail
HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/common.sh
. "$HERE/../../lib/common.sh"

UNINSTALL=0
while [ $# -gt 0 ]; do
    case "$1" in
        --uninstall) UNINSTALL=1 ;;
        --dry-run)   DRY_RUN=1 ;;
        -y|--yes)    ASSUME_YES=1 ;;
        -v|--verbose) VERBOSE=1 ;;
        -h|--help)
            cat <<'EOF'
Audio feature installer (CS8409 / MacBookPro14,3 speakers)

  --uninstall   dkms remove and delete /usr/src/snd_hda_macbookpro-0.1
  --dry-run     print actions only
  -y, --yes     assume yes
  -v, --verbose echo each command
EOF
            exit 0 ;;
        *) die "audio: unknown option: $1" ;;
    esac
    shift
done

DEST=/usr/src/snd_hda_macbookpro-0.1
SRC="$VENDORA_ROOT/third_party/snd_hda_macbookpro"
PATCH="$VENDORA_ROOT/features/audio/patch-jacktbl-linked-list.patch"

need_root
need_cmd uname

if [ "$UNINSTALL" = 1 ]; then
    log "Removing CS8409 DKMS module"
    if [ -f "$DEST/install.cirrus.driver.sh" ]; then
        run_sh "cd '$DEST' && bash install.cirrus.driver.sh -r"
    else
        try_run dkms remove snd_hda_macbookpro/0.1 --all
    fi
    run rm -rf "$DEST"
    run depmod -a
    log "Audio module removed. Reboot to return to the in-kernel codec driver."
    exit 0
fi

[ -d "$SRC" ] || die "missing vendored source: $SRC"
[ -f "$PATCH" ] || die "missing patch: $PATCH"

# --- build dependencies -----------------------------------------------------
missing=0
for c in dkms gcc make patch depmod; do
    have "$c" || { missing=1; warn "missing: $c"; }
done

if [ "$missing" = 1 ]; then
    warn "installing build dependencies"
    case "$(distro_family)" in
        fedora) run dnf install -y gcc make patch dkms xz kmod kernel-headers ;;
        debian) run apt-get update; run apt-get install -y build-essential dkms patch xz-utils kmod ;;
        arch)   run pacman -S --needed --noconfirm base-devel dkms patch xz kmod ;;
        void)   run xbps-install -Sy gcc make dkms patch xz kmod ;;
        *)      die "install dkms, gcc, make, patch manually, then re-run" ;;
    esac
fi
for c in dkms gcc make patch depmod; do
    have "$c" || die "required command still missing: $c"
done

if ! kernel_headers_ok; then
    warn "kernel headers for $(uname -r) are missing"
    install_kernel_headers || true
    kernel_headers_ok || die "kernel headers still missing: /lib/modules/$(uname -r)/build"
fi

# --- stage the source -------------------------------------------------------
log "Staging driver source in $DEST"
backup_file "$DEST"
run rm -rf "$DEST"
run mkdir -p "$DEST"
run cp -a "$SRC/." "$DEST/"

if [ -f "$DEST/makefiles/Makefile_cirrus" ] &&
   grep -q 'HDA_JACKTBL_LIST' "$DEST/makefiles/Makefile_cirrus"; then
    info "Fedora 7.3.6+ jacktbl fix already present"
else
    log "Applying jacktbl linked-list build fix"
    run_sh "cd '$DEST' && patch -p1 < '$PATCH'"
fi

# --- build + install --------------------------------------------------------
log "Building and installing with DKMS (this can take a minute)"
run_sh "cd '$DEST' && bash install.cirrus.driver.sh -i"

run depmod -a

# --- verify -----------------------------------------------------------------
if [ "$DRY_RUN" != 1 ]; then
    echo
    log "DKMS status"
    dkms status 2>&1 | grep -E 'snd_hda_macbookpro|snd-hda' || true
    if modinfo snd-hda-codec-cs8409 >/dev/null 2>&1; then
        modinfo snd-hda-codec-cs8409 2>/dev/null | grep -E '^(filename|version|srcversion):' || true
    else
        warn "module snd-hda-codec-cs8409 not found by modinfo"
    fi
fi

cat >&2 <<EOF

Audio driver installed (DKMS: snd_hda_macbookpro/0.1).

Reboot to load the new module:
  sudo reboot

After reboot, verify:
  dkms status
  modinfo snd-hda-codec-cs8409 | grep filename
  pactl list cards short
  speaker-test -c 2 -t sine -l 1

If a kernel update installs a new kernel, DKMS rebuilds automatically.
EOF
