#!/usr/bin/env bash
# Convenience wrapper around install.sh --uninstall.
set -euo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
exec bash "$ROOT/install.sh" --uninstall "$@"
