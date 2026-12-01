#!/usr/bin/env bash
# ==============================================================================
# 4_program_jtag.sh — Step 4: FPGA programming (.sof) and/or loading
# application ELF on the Terasic DE1 after explicit confirmation.
# Requires explicit flag --confirm-jtag to avoid programming
# Involuntary during automatic reconstruction.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=env_quartus_nios2.sh
source "$SCRIPT_DIR/env_quartus_nios2.sh"

usage() {
    cat >&2 <<EOF
Usage: $0 --confirm-jtag [--fpga | --elf | --all] <pio | pio_no_data_cache>
       $0 --confirm-jtag [--fpga | --elf | --all] --placement <onchip | sram | sdram> <nios2[esf]*>
  --confirm-jtag : Explicit confirmation is required before JTAG access.
  --placement    : Benchmark ELF memory placement.
  --fpga         : Programme uniquement le bitstream FPGA (.sof) via quartus_pgm.
  --elf          : Download and run the ELF only.
  --all          : Program the FPGA, then download and run the ELF (default).
EOF
}

CONFIRM=0
MODE="all"
CFG=""
PLACEMENT=""

while [ $# -gt 0 ]; do
    case "$1" in
        --confirm-jtag)
            CONFIRM=1
            shift
            ;;
        --fpga)
            MODE="fpga"
            shift
            ;;
        --elf)
            MODE="elf"
            shift
            ;;
        --all)
            MODE="all"
            shift
            ;;
        --placement)
            if [ $# -lt 2 ]; then
                echo "ERROR: --placement requires onchip, sram, or sdram." >&2
                exit 1
            fi
            PLACEMENT="$2"
            shift 2
            ;;
        pio|pio_no_data_cache)
            CFG="$1"
            shift
            ;;
        nios2e|nios2s_icache_512|nios2s_icache_2k|nios2f_caches_512|nios2f_caches_2k)
            CFG="$1"
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "ERROR: unknown argument '$1'" >&2
            usage
            exit 1
            ;;
    esac
done

if [ "$CONFIRM" -ne 1 ] || [ -z "$CFG" ]; then
    echo "ERROR: JTAG download requires --confirm-jtag and a configuration name." >&2
    usage
    exit 1
fi

SOF_FILE="$PROJECT_ROOT/Quartus/$CFG/output_files/top_nios_system.sof"
case "$CFG" in
    nios2[esf]*)
        if [ "$MODE" != "fpga" ]; then
            if [ -z "$PLACEMENT" ]; then
                echo "ERROR: benchmark ELF download requires --placement." >&2
                usage
                exit 1
            fi
            placement_instance "$PLACEMENT" >/dev/null
        fi
        ELF_FILE="$PROJECT_ROOT/Software/software_sqrt/build/$CFG/${PLACEMENT:-onchip}/app/isqrt_benchmark.elf"
        ;;
    *)
        if [ -n "$PLACEMENT" ]; then
            echo "ERROR: --placement applies only to benchmark configurations." >&2
            exit 1
        fi
        ELF_FILE="$PROJECT_ROOT/Software/$CFG/app/nios_pio.elf"
        ;;
esac

if [ "$MODE" = "fpga" ] || [ "$MODE" = "all" ]; then
    check_required_cmds quartus_pgm
    if [ ! -s "$SOF_FILE" ]; then
        echo "ERROR: bitstream not found : '$SOF_FILE'" >&2
        exit 1
    fi
    echo "=== [JTAG FPGA] Program '$SOF_FILE' ==="
    quartus_pgm -m JTAG -o "p;$SOF_FILE"
fi

if [ "$MODE" = "elf" ] || [ "$MODE" = "all" ]; then
    check_required_cmds nios2-download
    if [ ! -s "$ELF_FILE" ]; then
        echo "ERROR: ELF executable not found : '$ELF_FILE'" >&2
        exit 1
    fi
    echo "=== [JTAG Nios II] Download and run '$ELF_FILE' ==="
    nios2-download -g "$ELF_FILE"
fi
