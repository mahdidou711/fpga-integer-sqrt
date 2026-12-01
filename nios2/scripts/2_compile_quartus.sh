#!/usr/bin/env bash
# ==============================================================================
# 2_compile_quartus.sh — Step 2: Complete compilation Quartus II
# Runs Analysis & Synthesis, Fitter, Assembly and TimeQuest STA.
# No automatic call to quartus_pgm or nios2-download.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=env_quartus_nios2.sh
source "$SCRIPT_DIR/env_quartus_nios2.sh"

TARGET="${1:-all}"
CONFIGS="$(resolve_configs "$TARGET")"

check_required_cmds quartus_sh

for cfg in $CONFIGS; do
    HW_DIR="$PROJECT_ROOT/Quartus/$cfg"
    QIP_FILE="$HW_DIR/nios_system/synthesis/nios_system.qip"
    PROJECT="$(quartus_project_name "$HW_DIR")"

    for src in "$PROJECT.qpf" top_nios_system.qsf top_nios_system.sdc top_nios_system.vhd; do
        if [ ! -f "$HW_DIR/$src" ]; then
            echo "ERROR: missing Quartus source : '$HW_DIR/$src'" >&2
            exit 1
        fi
    done

    if [ ! -s "$QIP_FILE" ]; then
        echo "ERROR: '$QIP_FILE' is missing." >&2
        echo "         Run first: ./scripts/1_generate_qsys.sh $cfg" >&2
        exit 1
    fi

    echo "=== [Quartus II] Compile project '$cfg' ==="
    (
        cd "$HW_DIR"
        quartus_sh --flow compile "$PROJECT" -c top_nios_system
    )

    for out in top_nios_system.sof top_nios_system.fit.summary top_nios_system.sta.summary; do
        if [ ! -s "$HW_DIR/output_files/$out" ]; then
            echo "ERROR: missing Quartus output : '$HW_DIR/output_files/$out'" >&2
            exit 1
        fi
    done

    echo "=== Quartus build complete for '$cfg' : generated top_nios_system.sof and reports ==="
done
