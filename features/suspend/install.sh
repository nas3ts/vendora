#!/usr/bin/env bash
# Persist s2idle suspend.
#
# Deep S3 hangs on this machine. s2idle is the only candidate, but
# suspend/resume under it has not been thoroughly tested and may not work
# reliably; in limited testing the brcmfmac WiFi driver failed to come
# back (D3cold -> D0, -19).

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
Suspend feature installer (persist s2idle)

  --uninstall   remove mem_sleep_default=s2idle from the kernel command line
  --dry-run     print actions only
  -y, --yes     assume yes
  -v, --verbose echo each command
EOF
            exit 0 ;;
        *) die "suspend: unknown option: $1" ;;
    esac
    shift
done

ARG="mem_sleep_default=s2idle"
need_root

edit_file() {
    # edit_file FILE DESCRIPTION COMMAND...
    local file="$1"; shift
    local desc="$1"; shift
    [ -e "$file" ] || return 0
    if [ "$DRY_RUN" = 1 ]; then
        printf '[dry-run] %s: %s\n' "$file" "$desc" >&2
        return 0
    fi
    backup_file "$file"
    "$@"
}

remove_token() {
    local file="$1" token="$2"
    [ -e "$file" ] || return 0
    if [ "$DRY_RUN" = 1 ]; then
        printf '[dry-run] remove %s from %s\n' "$token" "$file" >&2
        return 0
    fi
    backup_file "$file"
    sed -i "s/[[:space:]]*${token}//g" "$file"
}

add_kernel_cmdline() {
    local file=/etc/kernel/cmdline
    [ -e "$file" ] || return 0
    grep -q -- "$ARG" "$file" && { info "$file already has $ARG"; return 0; }
    edit_file "$file" "append $ARG" sh -c "printf ' %s\\n' '$ARG' >> '$file'"
}

add_grub_cmdline() {
    local file=/etc/default/grub
    [ -e "$file" ] || return 0
    if grep -q -- "$ARG" "$file"; then
        info "$file already has $ARG"
        return 0
    fi
    if [ "$DRY_RUN" = 1 ]; then
        printf '[dry-run] add %s to GRUB_CMDLINE_LINUX in %s\n' "$ARG" "$file" >&2
        return 0
    fi
    backup_file "$file"
    if grep -q '^GRUB_CMDLINE_LINUX=' "$file"; then
        sed -i "s|^GRUB_CMDLINE_LINUX=\"\\(.*\\)\"$|GRUB_CMDLINE_LINUX=\"\\1 $ARG\"|" "$file"
    else
        printf 'GRUB_CMDLINE_LINUX="%s"\n' "$ARG" >>"$file"
    fi
}

family="$(distro_family)"

if [ "$UNINSTALL" = 1 ]; then
    log "Removing persistent s2idle setting"
    remove_token /etc/kernel/cmdline "$ARG"
    remove_token /etc/default/grub "$ARG"
    case "$family" in
        fedora)
            if have grubby; then
                run grubby --update-kernel=ALL --remove-args="$ARG"
            fi
            ;;
        debian)
            have update-grub && run update-grub
            ;;
        arch|void)
            have grub-mkconfig && run grub-mkconfig -o /boot/grub/grub.cfg
            ;;
    esac
    log "Removed. Deep S3 remains broken on this machine; do not set mem_sleep=deep."
    exit 0
fi

log "Persisting s2idle suspend"
case "$family" in
    fedora)
        add_kernel_cmdline
        add_grub_cmdline
        if have grubby; then
            run grubby --update-kernel=ALL --args="$ARG"
        else
            warn "grubby not found; /etc/kernel/cmdline is updated for future kernels"
        fi
        ;;
    debian)
        add_grub_cmdline
        have update-grub && run update-grub || warn "update-grub not found"
        ;;
    arch|void)
        add_grub_cmdline
        if have grub-mkconfig; then
            run grub-mkconfig -o /boot/grub/grub.cfg
        else
            warn "grub-mkconfig not found; add $ARG to your bootloader manually"
        fi
        ;;
    *)
        warn "unknown distro; add '$ARG' to the kernel command line manually"
        ;;
esac

# Apply to the running kernel too.
if [ -w /sys/power/mem_sleep ] && [ "$DRY_RUN" != 1 ]; then
    echo s2idle >/sys/power/mem_sleep 2>/dev/null || warn "could not set /sys/power/mem_sleep"
fi

if [ "$DRY_RUN" != 1 ]; then
    echo
    log "Current state"
    printf '  /sys/power/mem_sleep: %s\n' "$(cat /sys/power/mem_sleep 2>/dev/null || echo unknown)"
    if have grubby; then
        grubby --info=ALL 2>/dev/null | grep -o "$ARG" | sort -u || true
    fi
    grep -o "$ARG" /etc/kernel/cmdline 2>/dev/null | sort -u || true
fi

cat >&2 <<EOF

s2idle will be the default after the next boot.

Verify:
  cat /sys/power/mem_sleep        # expect: s2idle [deep]
  cat /proc/cmdline               # expect mem_sleep_default=s2idle

Known caveats:
  Suspend/resume under s2idle is NOT thoroughly tested; do not rely on it.
  WiFi (brcmfmac) failed to resume in limited testing:
    Unable to change power state from D3cold to D0, device inaccessible (-19)
  Deep S3 hangs; do not switch back to 'deep'.
EOF
