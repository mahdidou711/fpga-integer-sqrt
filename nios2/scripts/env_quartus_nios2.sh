#!/usr/bin/env bash
# ==============================================================================
# env_quartus_nios2.sh — Portable Quartus II / Qsys / Nios II EDS 13.0 SP1
# environment (no hard-coded project path).
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"
export PROJECT_ROOT

# Automatic detection of the Altera 13.0sp1 root if not defined in the environment
if [ -z "${ALTERA_ROOT:-}" ]; then
    for candidate in "$HOME/altera/13.0sp1" "/opt/altera/13.0sp1" "/usr/local/altera/13.0sp1"; do
        if [ -d "$candidate/quartus" ] && [ -d "$candidate/nios2eds" ]; then
            ALTERA_ROOT="$candidate"
            break
        fi
    done
fi

if [ -n "${ALTERA_ROOT:-}" ]; then
    export QUARTUS_ROOTDIR="${QUARTUS_ROOTDIR:-$ALTERA_ROOT/quartus}"
    export SOPC_KIT_NIOS2="${SOPC_KIT_NIOS2:-$ALTERA_ROOT/nios2eds}"
    export PATH="$QUARTUS_ROOTDIR/bin:$QUARTUS_ROOTDIR/sopc_builder/bin:$SOPC_KIT_NIOS2/bin:$SOPC_KIT_NIOS2/sdk2/bin:$SOPC_KIT_NIOS2/bin/gnu/H-i686-pc-linux-gnu/bin:$PATH"
fi

check_required_cmds() {
    local cmd
    for cmd in "$@"; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            echo "ERROR: required tool not found on PATH : '$cmd'" >&2
            echo "         Check the Quartus II / Nios II EDS 13.0 SP1 installation (ALTERA_ROOT)." >&2
            return 1
        fi
    done
}

check_university_program_ip() {
    if [ -z "${QUARTUS_ROOTDIR:-}" ]; then
        echo "ERROR: QUARTUS_ROOTDIR is unset." >&2
        return 1
    fi
    local ip_root="$QUARTUS_ROOTDIR/../ip/University_Program"
    local sram_tcl="$ip_root/Memory/altera_up_avalon_sram/altera_up_avalon_sram_hw.tcl"
    local clk_tcl="$ip_root/altera_up_clocks/altera_up_clocks_hw.tcl"

    if [ ! -f "$sram_tcl" ] || [ ! -f "$clk_tcl" ]; then
        echo "ERROR: Altera University Program IP is missing from '$ip_root'." >&2
        echo "         Required: altera_up_avalon_sram and altera_up_clocks." >&2
        echo "         See the Nios II README for installation instructions." >&2
        return 1
    fi
}

BENCHMARK_CONFIGS="nios2e nios2s_icache_512 nios2s_icache_2k nios2f_caches_512 nios2f_caches_2k"

# Square-root accelerators: Qsys generation and Quartus compilation only.
ACCELERATOR_CONFIGS="coprocessor_pio custom_instruction avalon_mm"

# Benchmark placements put instructions and data in the same memory.
# short name -> instance Qsys
BENCHMARK_PLACEMENTS="onchip sram sdram"

placement_instance() {
    case "$1" in
        onchip) echo "onchip_memory2_0" ;;
        sram)   echo "sram_0" ;;
        sdram)  echo "sdram" ;;
        *)
            echo "ERROR: unknown memory placement '$1' (onchip | sram | sdram)." >&2
            return 1
            ;;
    esac
}

resolve_configs() {
    local target="${1:-all}"
    case "$target" in
        all)
            echo "pio pio_no_data_cache"
            ;;
        pio|pio_no_data_cache)
            echo "$target"
            ;;
        benchmark)
            echo "$BENCHMARK_CONFIGS"
            ;;
        nios2e|nios2s_icache_512|nios2s_icache_2k|nios2f_caches_512|nios2f_caches_2k)
            echo "$target"
            ;;
        accelerators)
            echo "$ACCELERATOR_CONFIGS"
            ;;
        coprocessor_pio|custom_instruction|avalon_mm)
            echo "$target"
            ;;
        *)
            echo "ERROR: unknown configuration '$target'." >&2
            echo "         Allowed values: pio | pio_no_data_cache | all" >&2
            echo "                              benchmark | nios2e | nios2s_icache_512" >&2
            echo "                              nios2s_icache_2k | nios2f_caches_512" >&2
            echo "                              nios2f_caches_2k" >&2
            echo "                              accelerators | coprocessor_pio" >&2
            echo "                              custom_instruction | avalon_mm" >&2
            return 1
            ;;
    esac
}

# A unique Quartus project file of a directory (nios_pio.qpf or nios_sqrt.qpf).
quartus_project_name() {
    local hw_dir="$1"
    local qpfs=("$hw_dir"/*.qpf)
    if [ "${#qpfs[@]}" -ne 1 ] || [ ! -f "${qpfs[0]}" ]; then
        echo "ERROR: expected exactly one .qpf file in '$hw_dir'." >&2
        return 1
    fi
    basename "${qpfs[0]}" .qpf
}
