#!/usr/bin/env bash
# Shared helpers for vendora installers.
#
# Source this file from a feature installer:
#   . "$(dirname -- "${BASH_SOURCE[0]}")/../../lib/common.sh"
#
# Callers may pre-set DRY_RUN=1, ASSUME_YES=1, VERBOSE=1, VENDORA_USER,
# VENDORA_LOG, VENDORA_KB_NAME, VENDORA_DEBOUNCE_MS before sourcing.

set -euo pipefail

VENDORA_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
export VENDORA_ROOT

: "${DRY_RUN:=0}"
: "${ASSUME_YES:=0}"
: "${VERBOSE:=0}"
: "${VENDORA_LOG:=}"

# --- output -----------------------------------------------------------------

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*" >&2; }
info() { printf '    %s\n' "$*" >&2; }
warn() { printf '\033[1;33mwarning:\033[0m %s\n' "$*" >&2; }
err()  { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; }
die()  { err "$*"; exit 1; }

record() {
    [ -n "$VENDORA_LOG" ] || return 0
    # Put 2>/dev/null first so a failed append cannot leak "Permission denied"
    # when a dry run is executed without root.
    printf '%s %s\n' "$(date -Is)" "$*" 2>/dev/null >>"$VENDORA_LOG" || true
}

# --- command execution ------------------------------------------------------

have() { command -v "$1" >/dev/null 2>&1; }

run() {
    if [ "$DRY_RUN" = 1 ]; then
        # Let our own helpers print their precise dry-run form; plain commands
        # just echo once.
        if declare -F "$1" >/dev/null 2>&1; then
            "$@"
            return 0
        fi
        printf '[dry-run] %s\n' "$*" >&2
        record "[dry-run] $*"
        return 0
    fi
    if [ "$VERBOSE" = 1 ]; then printf '+ %s\n' "$*" >&2; fi
    record "+ $*"
    "$@"
}

try_run() { run "$@" || true; }

# Run a shell string (needed for redirections and pipes).
run_sh() {
    if [ "$DRY_RUN" = 1 ]; then
        printf '[dry-run] %s\n' "$*" >&2
        record "[dry-run] $*"
        return 0
    fi
    if [ "$VERBOSE" = 1 ]; then printf '+ %s\n' "$*" >&2; fi
    record "+ $*"
    bash -c "$*"
}

need_root() {
    # A dry run only prints commands, so it is safe to run unprivileged.
    [ "$DRY_RUN" = 1 ] && return 0
    [ "$(id -u)" = 0 ] || die "must run as root (use sudo, doas, or pkexec)"
}

need_cmd() {
    have "$1" || die "required command not found: $1"
}

# --- prompts ----------------------------------------------------------------

ask() {
    local q="$1" def="${2:-n}" ans=""
    if [ "$ASSUME_YES" = 1 ]; then return 0; fi
    if [ ! -t 0 ] && [ ! -e /dev/tty ]; then return 1; fi
    printf '%s [%s] ' "$q" "$([ "$def" = y ] && echo 'Y/n' || echo 'y/N')" >&2
    read -r ans </dev/tty || ans=""
    ans="${ans:-$def}"
    case "${ans,,}" in
        y|yes) return 0 ;;
        *) return 1 ;;
    esac
}

# --- distro -----------------------------------------------------------------

detect_distro() {
    if [ -r /etc/os-release ]; then
        # shellcheck disable=SC1091
        . /etc/os-release
    fi
    printf '%s\n' "${ID:-unknown}"
}

distro_family() {
    case "$(detect_distro)" in
        fedora|rhel|centos|rocky|almalinux) echo fedora ;;
        debian|ubuntu|linuxmint|pop)        echo debian ;;
        arch|manjaro|endeavouros)           echo arch ;;
        void)                               echo void ;;
        *)                                  echo unknown ;;
    esac
}

# --- desktop user -----------------------------------------------------------

target_user() {
    if [ -n "${VENDORA_USER:-}" ]; then printf '%s\n' "$VENDORA_USER"; return 0; fi
    if [ -n "${SUDO_USER:-}" ] && [ "$SUDO_USER" != root ]; then
        printf '%s\n' "$SUDO_USER"; return 0
    fi
    if [ -n "${PKEXEC_UID:-}" ]; then
        getent passwd "$PKEXEC_UID" | cut -d: -f1
        return 0
    fi
    local u=""
    if have loginctl; then
        u="$(loginctl list-users --no-legend 2>/dev/null | awk '$2 != 0 {print $2; exit}')"
    fi
    printf '%s\n' "${u:-${USER:-root}}"
}

as_user() {
    local u="$1"; shift
    local uid
    uid="$(id -u "$u")"
    if [ "$DRY_RUN" = 1 ]; then
        printf '[dry-run] runuser -u %s -- env XDG_RUNTIME_DIR=/run/user/%s %s\n' \
            "$u" "$uid" "$*" >&2
    elif [ "$(id -u)" = "$uid" ]; then
        "$@"
    elif have runuser; then
        runuser -u "$u" -- env XDG_RUNTIME_DIR="/run/user/$uid" "$@"
    else
        sudo -u "$u" env XDG_RUNTIME_DIR="/run/user/$uid" "$@"
    fi
}

# Like as_user, but always executes (for read-only queries during --dry-run).
as_user_now() {
    local u="$1"; shift
    local uid
    uid="$(id -u "$u")"
    if [ "$(id -u)" = "$uid" ]; then
        "$@"
    elif have runuser; then
        runuser -u "$u" -- env XDG_RUNTIME_DIR="/run/user/$uid" "$@"
    else
        sudo -u "$u" env XDG_RUNTIME_DIR="/run/user/$uid" "$@"
    fi
}

user_systemctl() {
    local u="$1"; shift
    local uid
    uid="$(id -u "$u")"
    if [ "$DRY_RUN" = 1 ]; then
        printf '[dry-run] runuser -u %s -- env XDG_RUNTIME_DIR=/run/user/%s systemctl --user %s\n' \
            "$u" "$uid" "$*" >&2
    elif [ "$(id -u)" = "$uid" ]; then
        systemctl --user "$@"
    elif have runuser; then
        runuser -u "$u" -- env XDG_RUNTIME_DIR="/run/user/$uid" systemctl --user "$@"
    else
        sudo -u "$u" env XDG_RUNTIME_DIR="/run/user/$uid" systemctl --user "$@"
    fi
}

# --- files ------------------------------------------------------------------

backup_file() {
    local f="$1" b
    [ -e "$f" ] || [ -L "$f" ] || return 0
    if [ "$DRY_RUN" = 1 ]; then
        printf '[dry-run] backup %s\n' "$f" >&2
        return 0
    fi
    b="${f}.vendora-bak.$(date +%Y%m%d-%H%M%S)"
    cp -a "$f" "$b"
    info "backed up $f -> $b"
}

install_file() {
    local src="$1" dest="$2" mode="$3" owner="${4:-root:root}"
    run install -D -o "${owner%%:*}" -g "${owner##*:}" -m "$mode" "$src" "$dest"
}

# Remove DEST only if it still matches SRC byte-for-byte.
remove_if_ours() {
    local src="$1" dest="$2"
    [ -e "$dest" ] || return 0
    if cmp -s "$src" "$dest"; then
        run rm -f "$dest"
    else
        warn "$dest differs from the packaged copy; leaving it in place"
    fi
}

# --- system helpers ---------------------------------------------------------

systemctl_available() {
    have systemctl && [ -d /run/systemd/system ]
}

kernel_headers_ok() {
    local k
    k="$(uname -r)"
    [ -e "/lib/modules/$k/build/Makefile" ]
}

install_kernel_headers() {
    local k family
    k="$(uname -r)"
    family="$(distro_family)"
    case "$family" in
        fedora)
            run dnf install -y "kernel-devel-$k" || run dnf install -y kernel-devel
            run dnf install -y kernel-headers || true
            ;;
        debian)
            run apt-get update
            run apt-get install -y "linux-headers-$k"
            ;;
        arch)
            run pacman -S --needed --noconfirm linux-headers
            ;;
        void)
            run xbps-install -Sy linux-headers
            ;;
        *)
            warn "unknown distro; install kernel headers for $k manually"
            return 1
            ;;
    esac
}
