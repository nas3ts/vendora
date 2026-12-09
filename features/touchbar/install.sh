#!/usr/bin/env bash
# Touch Bar (userspace hidraw daemon + Fn keymap + Plasma OSD).
#
# Nothing here loads a kernel module. The T1 iBridge interface 1.2 already
# enumerates as an ordinary boot keyboard; the daemon only drives the display
# and mode over hidraw.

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
Touch Bar feature installer

  --uninstall   remove the daemon, units, udev rules and OSD relay
  --dry-run     print actions only
  -y, --yes     assume yes
  -v, --verbose echo each command
EOF
            exit 0 ;;
        *) die "touchbar: unknown option: $1" ;;
    esac
    shift
done

DAEMON=/usr/local/sbin/t1-touchbar-daemon
UNIT=/etc/systemd/system/t1-touchbar.service
RULE99=/etc/udev/rules.d/99-t1-touchbar.rules
RULE39=/etc/udev/rules.d/39-usbmuxd.rules

DAEMON_SRC="$VENDORA_ROOT/files/touchbar/t1-touchbar-daemon.py"
OSD_SRC="$VENDORA_ROOT/files/touchbar/t1-osd-relay.py"
UNIT_SRC="$VENDORA_ROOT/files/touchbar/systemd/t1-touchbar.service"
OSD_UNIT_SRC="$VENDORA_ROOT/files/touchbar/systemd/t1-osd-relay.service"
RULE99_SRC="$VENDORA_ROOT/files/touchbar/udev/99-t1-touchbar.rules"
RULE39_SRC="$VENDORA_ROOT/files/touchbar/udev/39-usbmuxd.rules"

# Fedora 45 ships /usr/lib/udev/rules.d/39-usbmuxd.rules with a T1 exception
# (5ac/8600 -> bConfigurationValue=1). Debian/Ubuntu packages do not, so there
# the override is required. Only install it where the stock rule would
# unconfigure the iBridge.
needs_usbmuxd_override() {
    local p found=0
    for p in /usr/lib/udev/rules.d/39-usbmuxd.rules \
             /lib/udev/rules.d/39-usbmuxd.rules; do
        [ -f "$p" ] || continue
        found=1
        if grep -q '5ac/8600' "$p" && grep -q 'bConfigurationValue}="1"' "$p"; then
            return 1
        fi
    done
    [ "$found" = 1 ] && return 0
    return 1
}

need_root

user="$(target_user)"
home=""
if [ -n "$user" ] && getent passwd "$user" >/dev/null 2>&1; then
    home="$(getent passwd "$user" | cut -d: -f6)"
else
    user=""
fi

if [ "$UNINSTALL" = 1 ]; then
    log "Removing Touch Bar integration"
    try_run systemctl disable --now t1-touchbar.service
    if [ -n "$user" ]; then
        try_run user_systemctl "$user" disable --now t1-osd-relay.service
    fi

    run rm -f "$UNIT" "$RULE99" "$DAEMON" /run/t1-touchbar-osd
    # Only remove the override if this installer put it there and it is unmodified.
    if [ -f "$RULE39" ]; then
        remove_if_ours "$RULE39_SRC" "$RULE39"
    fi

    if [ -n "$user" ]; then
        run rm -f "$home/.local/bin/t1-osd-relay.py" \
                   "$home/.config/systemd/user/t1-osd-relay.service"
    fi

    run systemctl daemon-reload
    run udevadm control --reload-rules
    log "Touch Bar removed. The T1 keyboard still works as a normal keyboard."
    exit 0
fi

for f in "$DAEMON_SRC" "$OSD_SRC" "$UNIT_SRC" "$OSD_UNIT_SRC" "$RULE99_SRC" "$RULE39_SRC"; do
    [ -f "$f" ] || die "missing packaged file: $f"
done
need_cmd python3
need_cmd systemctl
need_cmd udevadm

log "Installing userspace Touch Bar daemon"
backup_file "$RULE99"
backup_file "$DAEMON"
backup_file "$UNIT"

# 39-usbmuxd.rules must sort before 99-t1-touchbar.rules: if usbmuxd
# unconfigures 05ac:8600 the hidraw nodes never appear. On Fedora the stock
# rule already has the T1 exception, so installing ours would be a regression.
if needs_usbmuxd_override; then
    backup_file "$RULE39"
    install_file "$RULE39_SRC" "$RULE39" 644
    info "installed 39-usbmuxd.rules override (stock rule would configure 05ac:8600 off)"
else
    info "stock usbmuxd rules already keep 05ac:8600 configured; no override needed"
fi
install_file "$RULE99_SRC"  "$RULE99"  644
install_file "$DAEMON_SRC"  "$DAEMON"  755
install_file "$UNIT_SRC"    "$UNIT"    644

run systemctl daemon-reload
run udevadm control --reload-rules
run systemctl enable t1-touchbar.service
try_run systemctl restart t1-touchbar.service

if [ -n "$user" ]; then
    log "Installing Plasma OSD relay for $user"
    group="$(id -gn "$user")"
    run install -d -o "$user" -g "$group" -m 755 "$home/.local/bin"
    run install -d -o "$user" -g "$group" -m 755 "$home/.config/systemd/user"
    install_file "$OSD_SRC"      "$home/.local/bin/t1-osd-relay.py"          755 "$user:$group"
    install_file "$OSD_UNIT_SRC" "$home/.config/systemd/user/t1-osd-relay.service" 644 "$user:$group"

    try_run user_systemctl "$user" daemon-reload
    try_run user_systemctl "$user" enable --now t1-osd-relay.service
else
    warn "no desktop user found; OSD relay not installed."
    warn "re-run with: sudo VENDORA_USER=<name> ./features/touchbar/install.sh"
fi

if [ "$DRY_RUN" != 1 ]; then
    if python3 -m py_compile "$DAEMON" 2>/dev/null; then
        info "daemon: syntax OK"
    else
        warn "daemon failed to compile; check $DAEMON"
    fi
    rm -rf /usr/local/sbin/__pycache__

    systemd-analyze verify "$UNIT" >/dev/null 2>&1 \
        && info "unit file: OK" \
        || warn "systemd-analyze verify reported issues for $UNIT"

    udevadm verify "$RULE99" >/dev/null 2>&1 \
        && info "udev rule: OK" \
        || warn "udevadm verify reported issues for $RULE99"

    if systemctl is-active --quiet t1-touchbar.service; then
        info "t1-touchbar.service: active"
    else
        warn "t1-touchbar.service is not active yet."
        warn "It starts from 99-t1-touchbar.rules when the T1 enumerates as 05ac:8600."
        warn "Check: journalctl -u t1-touchbar -n 50"
    fi
fi

cat >&2 <<EOF

Touch Bar installed.
  Fn + number row    -> real F1-F12 (Fn mode)
  Brightness keys    -> Plasma OSD (via t1-osd-relay.service)
  Daemon log         -> journalctl -fu t1-touchbar

Nothing in this feature loads a kernel module.
EOF
