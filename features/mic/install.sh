#!/usr/bin/env bash
# Internal microphone capture for the CS8409 codec.
#
# The duplex PipeWire profile already exists in stock Fedora; this feature
# selects it, picks the internal mic as the ALSA capture source and makes the
# capture chain persistent. It does not touch the headphone microphone path.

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
Microphone feature installer

  --uninstall   switch the card back to output-only (speakers)
  --dry-run     print actions only
  -y, --yes     assume yes
  -v, --verbose echo each command
EOF
            exit 0 ;;
        *) die "mic: unknown option: $1" ;;
    esac
    shift
done

need_root

user="$(target_user)"
if [ -z "$user" ] || ! getent passwd "$user" >/dev/null 2>&1; then
    die "no desktop user found; run with VENDORA_USER=<name>"
fi
uid="$(id -u "$user")"
[ -d "/run/user/$uid" ] || warn "no runtime dir for $user; log in to the desktop first"

# --- find the CS8409 codec --------------------------------------------------
card=""
for c in /proc/asound/card*/codec#*; do
    [ -e "$c" ] || continue
    if grep -qi 'Cirrus Logic CS8409' "$c" 2>/dev/null; then
        card="$(basename "$(dirname "$c")" | sed 's/^card//')"
        break
    fi
done
if [ -z "$card" ]; then
    die "Cirrus CS8409 codec not found; install the audio feature (and reboot) first"
fi
info "CS8409 is ALSA card $card"

# --- PipeWire card / source names ------------------------------------------
card_name=""
if as_user_now "$user" pactl info >/dev/null 2>&1; then
    card_name="$(as_user_now "$user" pactl list cards 2>/dev/null | awk -v RS='' '
        index($0, "Cirrus Logic CS8409") || index($0, "HDA Intel PCH") {
            if (match($0, /Name: [^\n]+/)) {
                print substr($0, RSTART + 6, RLENGTH - 6)
                exit
            }
        }')"
fi

if [ "$UNINSTALL" = 1 ]; then
    log "Restoring output-only card profile"
    if [ -n "$card_name" ]; then
        try_run as_user "$user" pactl set-card-profile "$card_name" output:analog-stereo
    else
        warn "PipeWire not reachable; nothing to reset live"
    fi
    log "Microphone settings left in place. Use pavucontrol to change them."
    exit 0
fi

# --- ALSA capture chain -----------------------------------------------------
log "Selecting internal mic as the ALSA capture source"
if ! amixer -c "$card" cget name="Capture Source" >/dev/null 2>&1; then
    warn "no 'Capture Source' control on card $card; skipping ALSA setup"
else
    run amixer -c "$card" cset "name='Capture Source'" "Internal Mic"
    run amixer -c "$card" cset "name='Internal Mic Capture Switch'" on
    run amixer -c "$card" cset "name='Internal Mic Capture Volume'" 63
    run amixer -c "$card" cset "name='Internal Mic Boost Volume'" 2
    if have alsactl; then
        run alsactl store
    fi
fi

# --- PipeWire duplex profile ------------------------------------------------
if [ -z "$card_name" ]; then
    warn "PipeWire is not reachable for $user; skipped profile/default-source setup"
    warn "Log in as $user and re-run: sudo ./features/mic/install.sh"
else
    log "Switching $card_name to the duplex profile"
    run as_user "$user" pactl set-card-profile "$card_name" output:analog-stereo+input:analog-stereo

    src_prefix="${card_name/alsa_card/alsa_input}"
    src_name="$(as_user_now "$user" pactl list sources short 2>/dev/null |
        grep -F "$src_prefix" | awk '{print $2; exit}')"
    if [ -n "$src_name" ]; then
        info "default source: $src_name"
        run as_user "$user" pactl set-default-source "$src_name"
        run as_user "$user" pactl set-source-mute "$src_name" 0
        run as_user "$user" pactl set-source-volume "$src_name" 100%
    else
        warn "could not find an input source for $src_prefix"
    fi
fi

# --- verify -----------------------------------------------------------------
if [ "$DRY_RUN" != 1 ]; then
    echo
    log "Capture chain"
    amixer -c "$card" cget name="Capture Source" 2>/dev/null | grep -E "Item #0|values=" || true
    amixer -c "$card" cget name="Internal Mic Capture Switch" 2>/dev/null | grep 'values=' || true
    if as_user_now "$user" pactl info >/dev/null 2>&1; then
        as_user_now "$user" pactl list sources short 2>/dev/null |
            grep -F "${card_name/alsa_card/alsa_input}" || true
    fi
fi

cat >&2 <<EOF

Microphone configured for internal capture.

Test it (records 3 s, then plays it back):
  arecord -d 3 -f cd /tmp/vendora-mic-test.wav && aplay /tmp/vendora-mic-test.wav

Live meter:
  pwvucontrol            # or: pavucontrol -> Input Devices

Notes:
  - Only the internal mic is configured. The headphone mic pass is upstream
    community work and is not enabled here.
  - Internal capture is confirmed working on the reference machine. If an
    app picks the wrong source, reset the default (see docs/MIC.md).
EOF
