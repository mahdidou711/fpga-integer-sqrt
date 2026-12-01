#!/usr/bin/env bash
# ==============================================================================
# 3_build_software.sh — Step 3: Generation of BSP HAL and compilation of ELF
# Regenerates the BSP for the current project location (relative resolution),
# generates the Application Makefile and compiles nios_pio.elf (PIO designs).
# Benchmark: for each nios2[esf]* project, a BSP and an ELF isqrt_benchmark.elf
# by memory placement (onchip, sram, sdram) in
# Software/software_sqrt/build/<project>/<placement>/.
# The accelerator configurations are not handled here: their applications are
# built with the Nios II Software Build Tools for Eclipse (see ../README.md).
# No automatic call to nios2-download or quartus_pgm.
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=env_quartus_nios2.sh
source "$SCRIPT_DIR/env_quartus_nios2.sh"

TARGET="${1:-all}"
CONFIGS="$(resolve_configs "$TARGET")"

# Rejected before any tool is called or any file is removed.
for cfg in $CONFIGS; do
    case " $ACCELERATOR_CONFIGS " in
        *" $cfg "*)
            echo "ERROR: '$cfg' software is built with the Nios II Software Build Tools for Eclipse." >&2
            echo "         See 'Accelerator applications' in the Nios II README." >&2
            exit 1
            ;;
    esac
done

check_required_cmds nios2-bsp nios2-app-generate-makefile make nios2-elf-gcc

# ------------------------------------------------------------------------------
# Benchmark: a single app/main.c source, identical options for the 15 ELFs.
# .text, .rodata, .rwdata, .bss, heap and stack in the placement memory.
# Compact settings, without system timer (no interruption),
# timer_0 in timestamp timer, -O2 for BSP and application.
# ------------------------------------------------------------------------------
build_benchmark() {
    local cfg="$1"
    local hw_dir="$PROJECT_ROOT/Quartus/$cfg"
    local sw_dir="$PROJECT_ROOT/Software/software_sqrt"
    local sopcinfo="$hw_dir/nios_system.sopcinfo"
    local main_c="$sw_dir/app/main.c"
    local placement mem build_dir bsp_dir app_dir elf

    if [ ! -s "$sopcinfo" ]; then
        echo "ERROR: descriptor '$sopcinfo' not found." >&2
        echo "         Run first: ./scripts/1_generate_qsys.sh $cfg" >&2
        exit 1
    fi
    if [ ! -f "$main_c" ]; then
        echo "ERROR: C source file not found : '$main_c'" >&2
        exit 1
    fi

    for placement in $BENCHMARK_PLACEMENTS; do
        mem="$(placement_instance "$placement")"
        build_dir="$sw_dir/build/$cfg/$placement"
        bsp_dir="$build_dir/bsp"
        app_dir="$build_dir/app"
        elf="$app_dir/isqrt_benchmark.elf"

        echo "=== [Nios II BSP] '$cfg', placement '$placement' ($mem) ==="
        rm -rf "$build_dir"
        mkdir -p "$bsp_dir" "$app_dir"

        nios2-bsp hal "$bsp_dir" "$sopcinfo" \
            --default_sections_mapping "$mem" \
            --default_sys_timer none \
            --set hal.timestamp_timer timer_0 \
            --set hal.make.bsp_cflags_optimization -O2 \
            --set hal.enable_small_c_library true \
            --set hal.enable_reduced_device_drivers true \
            --set hal.enable_lightweight_device_driver_api true \
            --set hal.enable_exit false \
            --set hal.enable_clean_exit false \
            --set hal.enable_c_plus_plus false \
            --set altera_avalon_jtag_uart_driver.enable_small_driver true

        echo "=== [Nios II App] application Makefile '$cfg/$placement' ==="
        nios2-app-generate-makefile \
            --app-dir "$app_dir" \
            --bsp-dir "$bsp_dir" \
            --src-files "$main_c" \
            --elf-name isqrt_benchmark.elf \
            --set APP_CFLAGS_OPTIMIZATION -O2

        echo "=== [Nios II Make] isqrt_benchmark.elf '$cfg/$placement' ==="
        make -C "$app_dir"

        if [ ! -s "$elf" ]; then
            echo "ERROR: ELF output was not produced : '$elf'" >&2
            exit 1
        fi
        echo "=== Software build complete for '$cfg/$placement' : '$elf' generated ==="
    done
}

for cfg in $CONFIGS; do
    case "$cfg" in
        nios2[esf]*)
            build_benchmark "$cfg"
            continue
            ;;
    esac

    HW_DIR="$PROJECT_ROOT/Quartus/$cfg"
    SW_DIR="$PROJECT_ROOT/Software/$cfg"
    SOPCINFO="$HW_DIR/nios_system.sopcinfo"
    BSP_DIR="$SW_DIR/bsp"
    APP_DIR="$SW_DIR/app"
    MAIN_C="$APP_DIR/main.c"
    ELF_FILE="$APP_DIR/nios_pio.elf"

    if [ ! -s "$SOPCINFO" ]; then
        echo "ERROR: descriptor '$SOPCINFO' not found." >&2
        echo "         Run first: ./scripts/1_generate_qsys.sh $cfg" >&2
        exit 1
    fi

    if [ ! -f "$MAIN_C" ]; then
        echo "ERROR: C source file not found : '$MAIN_C'" >&2
        exit 1
    fi

    echo "=== [Nios II BSP] Generate BSP for '$cfg' ==="
    rm -rf "$BSP_DIR" "$APP_DIR/obj" "$APP_DIR/Makefile" "$ELF_FILE" "$APP_DIR/nios_pio.map" "$APP_DIR/nios_pio.objdump"
    mkdir -p "$BSP_DIR"

    nios2-bsp hal "$BSP_DIR" "$SOPCINFO" \
        --default_sections_mapping sram_0 \
        --default_sys_timer none

    echo "=== [Nios II App] Generate application Makefile for '$cfg' ==="
    nios2-app-generate-makefile \
        --app-dir "$APP_DIR" \
        --bsp-dir "$BSP_DIR" \
        --src-files "$MAIN_C" \
        --elf-name nios_pio.elf

    echo "=== [Nios II Make] Compile nios_pio.elf for '$cfg' ==="
    make -C "$APP_DIR"

    if [ ! -s "$ELF_FILE" ]; then
        echo "ERROR: ELF output was not produced : '$ELF_FILE'" >&2
        exit 1
    fi

    echo "=== Software build complete for '$cfg' : '$ELF_FILE' generated ==="
done
