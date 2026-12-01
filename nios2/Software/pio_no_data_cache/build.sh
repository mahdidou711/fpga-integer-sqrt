#!/usr/bin/env bash
# ==============================================================================
# build.sh — Wrapper portable for Software/pio_no_data_cache
# By default (or with --build-only), regenerates BSP and compiles nios_pio.elf
# via scripts/3_build_software.sh WITHOUT automatically programs the DE1 card.
# To download the ELF via JTAG, pass explicitly: --download
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(CDPATH= cd -- "$SCRIPT_DIR/../.." && pwd)"

DO_DOWNLOAD=0
for arg in "$@"; do
    case "$arg" in
        --build-only)
            DO_DOWNLOAD=0
            ;;
        --download)
            DO_DOWNLOAD=1
            ;;
        *)
            echo "Usage: $0 [--build-only | --download]" >&2
            exit 1
            ;;
    esac
done

"$PROJECT_ROOT/scripts/3_build_software.sh" pio_no_data_cache

if [ "$DO_DOWNLOAD" -eq 1 ]; then
    "$PROJECT_ROOT/scripts/4_program_jtag.sh" --confirm-jtag --elf pio_no_data_cache
fi
