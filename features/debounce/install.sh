#!/usr/bin/env bash
# Keyboard chatter filter.
#
# This installs a system service (not a user service) because the root Touch
# Bar daemon reads KEY_FN from the filter's "(debounced)" clone. It is optional:
# without it the daemon reads the real Apple SPI Keyboard directly.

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
Debounce feature installer

  --uninstall   remove the system service and script
  --dry-run     print actions only
  -y, --yes     assume yes
  -v, --verbose echo each command

Environment:
  VENDORA_KB_NAME=name    keyboard name fragment (default: Apple SPI Keyboard)
  VENDORA_DEBOUNCE_MS=n   threshold in milliseconds (default 75)
EOF
            exit 0 ;;
        *) die "debounce: unknown option: $1" ;;
    esac
    shift
done

SCRIPT=/usr/local/bin/kb-debounce.py
UNIT=/etc/systemd/system/kb-debounce.service
SRC="$VENDORA_ROOT/third_party/kb-debounce/kb-debounce.py"

need_root

if [ "$UNINSTALL" = 1 ]; then
    log "Removing keyboard debounce filter"
    try_run systemctl disable --now kb-debounce.service
    run rm -f "$UNIT" "$SCRIPT"
    run systemctl daemon-reload
    log "Debounce removed. The Touch Bar daemon falls back to the real keyboard."
    exit 0
fi

[ -f "$SRC" ] || die "missing packaged file: $SRC"
need_cmd python3
need_cmd systemctl

# --- dependency: python3-evdev ---------------------------------------------
if ! python3 -c 'import evdev' >/dev/null 2>&1; then
    warn "python3-evdev is required by the debounce filter"
    if ask "Install python3-evdev now?" y; then
        case "$(distro_family)" in
            fedora) run dnf install -y python3-evdev ;;
            debian) run apt-get update; run apt-get install -y python3-evdev ;;
            arch)   run pacman -S --needed --noconfirm python-evdev ;;
            void)   run xbps-install -Sy python3-evdev ;;
            *)      die "install python3-evdev manually, then re-run" ;;
        esac
    else
        die "python3-evdev is required"
    fi
fi
python3 -c 'import evdev' >/dev/null 2>&1 || die "python3-evdev is still not importable"

# --- detect the keyboard ----------------------------------------------------
KB_NAME="${VENDORA_KB_NAME:-}"
if [ -z "$KB_NAME" ] && [ -r /proc/bus/input/devices ]; then
    # Prefer the real keyboard; the "(debounced)" clone must never be picked,
    # or the filter would grab its own virtual device.
    KB_NAME="$(awk -F'"' '/^N: Name=/ && /Apple SPI Keyboard/ && !/\(debounced\)/ {print $2; exit}' /proc/bus/input/devices)"
fi
KB_NAME="${KB_NAME:-Apple SPI Keyboard}"
THRESHOLD="${VENDORA_DEBOUNCE_MS:-75}"
case "$THRESHOLD" in
    ''|*[!0-9]*) die "VENDORA_DEBOUNCE_MS must be an integer (got: $THRESHOLD)" ;;
esac

log "Installing debounce filter for '$KB_NAME' (threshold ${THRESHOLD} ms)"
backup_file "$SCRIPT"
backup_file "$UNIT"

install_file "$SRC" "$SCRIPT" 755

TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT
cat >"$TMP" <<EOF
[Unit]
Description=Keyboard debounce filter (vendora)
Documentation=https://github.com/nas3ts/vendora
After=local-fs.target
StartLimitIntervalSec=30
StartLimitBurst=10

[Service]
Type=simple
ExecStart=/usr/bin/python3 $SCRIPT --name "$KB_NAME" --threshold $THRESHOLD
Restart=on-failure
RestartSec=2

[Install]
WantedBy=multi-user.target
EOF
install_file "$TMP" "$UNIT" 644

run systemctl daemon-reload
run systemctl enable --now kb-debounce.service

if [ "$DRY_RUN" != 1 ]; then
    sleep 1
    if grep -q '(debounced)' /proc/bus/input/devices 2>/dev/null; then
        info "debounced keyboard clone is present"
    else
        warn "no '(debounced)' clone yet; check: journalctl -u kb-debounce -n 50"
    fi
    if systemctl is-active --quiet kb-debounce.service; then
        info "kb-debounce.service: active"
    else
        warn "kb-debounce.service is not active"
    fi
fi

cat >&2 <<EOF

Debounce installed as a system service.
  Status  -> systemctl status kb-debounce
  Logs    -> journalctl -u kb-debounce -f
  Disable -> sudo ./features/debounce/install.sh --uninstall

The Touch Bar daemon reads KEY_FN from the "(debounced)" clone when present.
EOF
