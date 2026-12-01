#!/usr/bin/env bash
# ==============================================================================
# 1_generate_qsys.sh — Step 1: Generation Qsys (ip-generate)
# Generates the synthesis RTL (nios_system.qip), the software descriptor
# (nios_system.sopcinfo), the VHDL component (.cmp) and the HTML report.
# No call to Quartus Fitter or JTAG (quartus_pgm / nios2-download).
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=env_quartus_nios2.sh
source "$SCRIPT_DIR/env_quartus_nios2.sh"

TARGET="${1:-all}"
CONFIGS="$(resolve_configs "$TARGET")"

check_required_cmds ip-generate
check_university_program_ip

for cfg in $CONFIGS; do
    HW_DIR="$PROJECT_ROOT/Quartus/$cfg"
    QSYS_FILE="$HW_DIR/nios_system.qsys"
    SYNTH_DIR="$HW_DIR/nios_system/synthesis"

    if [ ! -f "$QSYS_FILE" ]; then
        echo "ERROR: Qsys file not found : '$QSYS_FILE'" >&2
        exit 1
    fi

    echo "=== [1/1] Generate Qsys output (ip-generate) for '$cfg' ==="
    mkdir -p "$SYNTH_DIR"

    ip-generate \
        --project-directory="$HW_DIR/" \
        --output-directory="$SYNTH_DIR/" \
        --file-set=QUARTUS_SYNTH \
        --report-file=sopcinfo:"$HW_DIR/nios_system.sopcinfo" \
        --report-file=html:"$HW_DIR/nios_system.html" \
        --report-file=qip:"$SYNTH_DIR/nios_system.qip" \
        --report-file=cmp:"$HW_DIR/nios_system.cmp" \
        --report-file=svd \
        --system-info=DEVICE_FAMILY="Cyclone II" \
        --system-info=DEVICE=EP2C20F484C7 \
        --system-info=DEVICE_SPEEDGRADE=7 \
        --component-file="$QSYS_FILE" \
        --language=VHDL

    if [ ! -s "$SYNTH_DIR/nios_system.qip" ] || [ ! -s "$HW_DIR/nios_system.sopcinfo" ]; then
        echo "ERROR: incomplete Qsys generation for '$cfg' (missing .qip or .sopcinfo)." >&2
        exit 1
    fi

    echo "=== Qsys generation complete for '$cfg' : generated nios_system.qip and nios_system.sopcinfo ==="
done
