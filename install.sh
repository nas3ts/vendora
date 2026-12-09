#!/usr/bin/env bash
# vendora - modular installer for MacBookPro14,3 Linux fixes.
#
# Interactive by default; every feature can also be selected with flags.
# Run as root:
#   sudo ./install.sh
#   sudo ./install.sh --all -y
#   sudo ./install.sh --only touchbar,audio
#   sudo ./install.sh --dry-run --all

set -euo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
. "$ROOT/lib/common.sh"

# Install order matters: the Touch Bar unit Wants=kb-debounce.service, so put
# the debounce filter first when both are selected.
FEATURES=(debounce touchbar audio mic suspend)

# Features included in --all and in the menu's "all verified" shortcut.
# Anything else is unverified and must be selected explicitly.
VERIFIED_FEATURES=(debounce touchbar audio mic)

is_verified() {
    local i
    for i in "${VERIFIED_FEATURES[@]}"; do
        [ "$i" = "$1" ] && return 0
    done
    return 1
}

feature_desc() {
    case "$1" in
        debounce) echo "Keyboard chatter filter (optional; also feeds KEY_FN to the Touch Bar daemon)" ;;
        touchbar) echo "Userspace Touch Bar daemon + Fn keys + Plasma brightness OSD" ;;
        audio)    echo "CS8409 speakers via the snd_hda_macbookpro DKMS module" ;;
        mic)      echo "Internal microphone capture (duplex profile + ALSA capture source)" ;;
        suspend)  echo "Persist s2idle as the default sleep state (untested; deep S3 hangs here)" ;;
        *)        echo "" ;;
    esac
}

usage() {
    cat <<'EOF'
vendora installer

Usage: sudo ./install.sh [options]

  -a, --all              install every verified feature (suspend excluded; use --only suspend)
  -o, --only LIST        comma-separated: debounce,touchbar,audio,mic,suspend
  -u, --uninstall        uninstall instead of install
  -n, --dry-run          print actions without changing the system
  -y, --yes              assume yes for prompts (non-interactive)
  -v, --verbose          echo each command
  -l, --list             list features and exit
  -h, --help             show this help

Environment:
  VENDORA_USER=name      desktop user for OSD relay and microphone settings
  VENDORA_KB_NAME=name   keyboard name fragment for the debounce filter
  VENDORA_DEBOUNCE_MS=n  debounce threshold in milliseconds (default 75)

Examples:
  sudo ./install.sh
  sudo ./install.sh --only touchbar,debounce
  sudo ./install.sh --uninstall --all
EOF
}

UNINSTALL=0
SELECTED=()

add_feature() {
    local f="$1" existing
    for existing in "${SELECTED[@]:-}"; do
        [ "$existing" = "$f" ] && return 0
    done
    SELECTED+=("$f")
}

is_feature() {
    case "$1" in
        debounce|touchbar|audio|mic|suspend) return 0 ;;
        *) return 1 ;;
    esac
}

parse_list() {
    local list="$1" f
    IFS=',' read -r -a parts <<<"$list"
    for f in "${parts[@]}"; do
        f="$(printf '%s' "$f" | tr -d '[:space:]')"
        [ -n "$f" ] || continue
        is_feature "$f" || die "unknown feature: $f"
        add_feature "$f"
    done
}

while [ $# -gt 0 ]; do
    case "$1" in
        -a|--all)       for f in "${VERIFIED_FEATURES[@]}"; do add_feature "$f"; done ;;
        -o|--only)      [ $# -ge 2 ] || die "--only needs a value"; parse_list "$2"; shift ;;
        -u|--uninstall) UNINSTALL=1 ;;
        -n|--dry-run)   DRY_RUN=1 ;;
        -y|--yes)       ASSUME_YES=1 ;;
        -v|--verbose)   VERBOSE=1 ;;
        -l|--list)
            for f in "${FEATURES[@]}"; do printf '  %-9s %s%s\n' "$f" "$(feature_desc "$f")" "$(is_verified "$f" || echo ' [untested — not in --all]')"; done
            exit 0
            ;;
        -h|--help)      usage; exit 0 ;;
        *)              die "unknown option: $1 (try --help)" ;;
    esac
    shift
done

if [ "${#SELECTED[@]}" -eq 0 ]; then
    if [ ! -t 0 ] && [ ! -e /dev/tty ]; then
        die "no feature selected and no terminal for the interactive menu"
    fi
    if [ "$UNINSTALL" = 1 ]; then
        printf '\n%s\n\n' "vendora - choose what to uninstall"
    else
        printf '\n%s\n\n' "vendora - choose what to install"
    fi
    i=1
    for f in "${FEATURES[@]}"; do
        printf '  %d) %-9s %s%s\n' "$i" "$f" "$(feature_desc "$f")" "$(is_verified "$f" || echo ' [untested — explicit selection only]')"
        i=$((i + 1))
    done
    printf '\n  a) all verified features (suspend excluded; select it by number/name explicitly)\n  q) quit\n\n'
    printf 'Selection (numbers and/or names, comma-separated): ' >&2
    read -r choice </dev/tty || choice=""
    case "${choice,,}" in
        q|quit|"") exit 0 ;;
        a|all)     for f in "${VERIFIED_FEATURES[@]}"; do add_feature "$f"; done ;;
        *)
            IFS=',' read -r -a parts <<<"$choice"
            for part in "${parts[@]}"; do
                part="$(printf '%s' "$part" | tr -d '[:space:]')"
                [ -n "$part" ] || continue
                case "$part" in
                    1) add_feature debounce ;;
                    2) add_feature touchbar ;;
                    3) add_feature audio ;;
                    4) add_feature mic ;;
                    5) add_feature suspend ;;
                    *)
                        is_feature "$part" || die "unknown selection: $part"
                        add_feature "$part"
                        ;;
                esac
            done
            ;;
    esac
fi

[ "${#SELECTED[@]}" -gt 0 ] || exit 0

# Unverified features are opt-in only: reachable via --only or the menu,
# never via --all. Warn so the choice is deliberate, not accidental.
for f in "${SELECTED[@]}"; do
    is_verified "$f" || warn "feature '$f' is untested/unverified (selected explicitly; not part of --all) — do not rely on it"
done

need_root

export DRY_RUN ASSUME_YES VERBOSE
export VENDORA_USER="${VENDORA_USER:-}"
export VENDORA_KB_NAME="${VENDORA_KB_NAME:-}"
export VENDORA_DEBOUNCE_MS="${VENDORA_DEBOUNCE_MS:-}"

if [ "$DRY_RUN" = 1 ] && [ "$(id -u)" != 0 ]; then
    LOG="${VENDORA_LOG:-/tmp/vendora-dry-run.log}"
else
    LOG="${VENDORA_LOG:-/var/log/vendora-install.log}"
fi
if [ "$DRY_RUN" != 1 ]; then
    : >"$LOG" 2>/dev/null || warn "cannot write $LOG; continuing without a log"
fi
export VENDORA_LOG="$LOG"

for f in "${FEATURES[@]}"; do
    for selected in "${SELECTED[@]}"; do
        [ "$selected" = "$f" ] || continue
        if [ "$UNINSTALL" = 1 ]; then
            log "Uninstalling: $f"
            bash "$ROOT/features/$f/install.sh" --uninstall
        else
            log "Installing: $f"
            bash "$ROOT/features/$f/install.sh"
        fi
    done
done

printf '\n'
log "Done."
info "Log: $LOG"
if [ "$UNINSTALL" != 1 ]; then
    cat >&2 <<'EOF'
    Reboot recommended if the audio module was rebuilt.
    Verify:
      systemctl status t1-touchbar
      journalctl -fu t1-touchbar
      cat /sys/power/mem_sleep
      pactl list cards short
EOF
fi
