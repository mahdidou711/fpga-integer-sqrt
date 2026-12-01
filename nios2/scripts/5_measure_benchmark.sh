#!/usr/bin/env bash
# Measure five Nios II cores across three memory placements.
# After loading the FPGA image, stop any program already in RAM. Attach and
# flush the JTAG terminal before downloading the benchmark ELF. Capture until
# MEASUREMENT_END or timeout. Preserve failed logs for diagnosis and retry.
# Raw logs: results/benchmark/measurements/run_<k>/<config>__<placement>.log
set -euo pipefail

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=env_quartus_nios2.sh
source "$SCRIPT_DIR/env_quartus_nios2.sh"

RUN_COUNT=2
TIMEOUT_SECONDS=120        # Per-run timeout in seconds.
MAX_ATTEMPTS=2
CONFIRM=0
ANALYZE_ONLY=0
ONLY_CFG=""
ONLY_PLACEMENT=""
ONLY_RUN=""
ROOT_COUNT=20000
EXPECTED_FREQUENCY=50000000

RESULT_DIR="$PROJECT_ROOT/results/benchmark/measurements"
TRACE="$RESULT_DIR/benchmark_campaign.log"

usage() {
    cat >&2 <<EOF
Usage: $0 --confirm-jtag [options]
        $0 --analyze-only [options]
  --confirm-jtag      Explicit confirmation is required for hardware access.
  --config <name>      Run one benchmark configuration.
  --placement <memory>  Select onchip, sram, or sdram.
  --run <k>          Select run k (1..N).
  --runs <N>      Number of runs (default: $RUN_COUNT).
  --timeout <s>         Timeout per run (default: ${TIMEOUT_SECONDS} s).
  --analyze-only     Validate existing logs and regenerate
                      the summary tables without JTAG.
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --confirm-jtag) CONFIRM=1; shift ;;
        --analyze-only) ANALYZE_ONLY=1; shift ;;
        --config|--placement|--run|--runs|--timeout)
            if [ $# -lt 2 ]; then
                echo "ERROR: $1 requires a value." >&2
                exit 1
            fi
            case "$1" in
                --config) ONLY_CFG="$2" ;;
                --placement) ONLY_PLACEMENT="$2" ;;
                --run) ONLY_RUN="$2" ;;
                --runs) RUN_COUNT="$2" ;;
                --timeout) TIMEOUT_SECONDS="$2" ;;
            esac
            shift 2
            ;;
        -h|--help) usage; exit 0 ;;
        *) echo "ERROR: unknown argument '$1'" >&2; usage; exit 1 ;;
    esac
done

if [ "$CONFIRM" -ne 1 ] && [ "$ANALYZE_ONLY" -ne 1 ]; then
    echo "ERROR: the JTAG campaign requires --confirm-jtag." >&2
    usage
    exit 1
fi

case "$RUN_COUNT$TIMEOUT_SECONDS" in
    *[!0-9]*|"") echo "ERROR: --runs and --timeout require positive integers." >&2; exit 1 ;;
esac

# Selection of configurations, placements and runs.
CONFIGS="$BENCHMARK_CONFIGS"
if [ -n "$ONLY_CFG" ]; then
    CONFIGS="$(resolve_configs "$ONLY_CFG")"
fi
for cfg in $CONFIGS; do
    case " $BENCHMARK_CONFIGS " in
        *" $cfg "*) ;;
        *)
            echo "ERROR: '$cfg' is not a software benchmark configuration." >&2
            exit 1
            ;;
    esac
done
PLACEMENTS="$BENCHMARK_PLACEMENTS"
if [ -n "$ONLY_PLACEMENT" ]; then
    placement_instance "$ONLY_PLACEMENT" >/dev/null
    PLACEMENTS="$ONLY_PLACEMENT"
fi
RUNS="$(seq 1 "$RUN_COUNT")"
if [ -n "$ONLY_RUN" ]; then
    RUNS="$ONLY_RUN"
fi

sof_path()  { echo "$PROJECT_ROOT/Quartus/$1/output_files/top_nios_system.sof"; }
elf_path()  { echo "$PROJECT_ROOT/Software/software_sqrt/build/$1/$2/app/isqrt_benchmark.elf"; }
log_path()  { echo "$RESULT_DIR/run_$3/$1__$2.log"; }

trace() { printf '%s %s\n' "$(date '+%Y-%m-%dT%H:%M:%S%z')" "$*" | tee -a "$TRACE" >&2; }

# ------------------------------------------------------------------------------
# JTAG campaign
# ------------------------------------------------------------------------------

# Cleanly stops the capture: the whole process group of the terminal.
stop_terminal() {
    local pid="$1"
    if kill -0 "$pid" 2>/dev/null; then
        kill -TERM -- "-$pid" 2>/dev/null || kill -TERM "$pid" 2>/dev/null || true
        sleep 1
        kill -KILL -- "-$pid" 2>/dev/null || true
    fi
    wait "$pid" 2>/dev/null || true
}

# Compliant log: first line MEASUREMENT_BEGIN, one begin/end pair,
# CPU and call_isqrt placement conforming to the configuration started.
valid_log() {
    local cfg="$1" pl="$2" j="$3" start_count end_count first_line impl_a ic_a dc_a adr
    [ -s "$j" ] || return 1
    start_count="$(tr -d '\r' <"$j" | grep -c '^MEASUREMENT_BEGIN$' || true)"
    end_count="$(tr -d '\r' <"$j" | grep -c '^MEASUREMENT_END$' || true)"
    first_line="$(tr -d '\r' <"$j" | head -n 1)"
    [ "$start_count" -eq 1 ] && [ "$end_count" -eq 1 ] && [ "$first_line" = "MEASUREMENT_BEGIN" ] || return 1
    read -r impl_a ic_a dc_a <<<"$(expected_cpu "$cfg")"
    [ "$(value "$j" cpu_impl)" = "$impl_a" ] || return 1
    [ "$(value "$j" cpu_icache)" = "$ic_a" ] || return 1
    [ "$(value "$j" cpu_dcache)" = "$dc_a" ] || return 1
    adr="$(value "$j" kernel_address)"
    case "$adr" in "$(expected_address "$pl")"*) return 0 ;; esac
    return 1
}

# An execution: $1 config, $2 placement, $3 run, $4 attempt. Return 0 if
# the log contains both MEASUREMENT_BEGIN and MEASUREMENT_END.
measure_once() {
    local cfg="$1" pl="$2" k="$3" trial="$4"
    local sof elf log err tpid rc start_time
    sof="$(sof_path "$cfg")"
    elf="$(elf_path "$cfg" "$pl")"
    log="$(log_path "$cfg" "$pl" "$k")"
    err="$log.stderr.tmp"
    mkdir -p "$(dirname "$log")"

    trace "[$cfg/$pl run $k attempt $trial] quartus_pgm -m JTAG -o p;$sof"
    if ! quartus_pgm -m JTAG -o "p;$sof" >>"$TRACE" 2>&1; then
        trace "[$cfg/$pl] FAILED quartus_pgm"
        return 1
    fi

    trace "[$cfg/$pl] nios2-download --stop (stop any prior program)"
    if ! nios2-download --stop >>"$TRACE" 2>&1; then
        trace "[$cfg/$pl] FAILED nios2-download --stop"
        return 1
    fi

    : >"$log"
    # Terminal in its own process group; --quiet: the log does not
    # contains that the output of the program; -o is a safety net
    # additional tool side.
    setsid nios2-terminal --quiet --flush --no-quit-on-ctrl-d -o "$((TIMEOUT_SECONDS + 10))" \
        >"$log" 2>"$err" &
    tpid=$!

    # Let the terminal attach to the JTAG UART before starting the program.
    sleep 3
    if ! kill -0 "$tpid" 2>/dev/null; then
        trace "[$cfg/$pl] FAILED nios2-terminal stopped before downloading the ELF : $(tr '\n' ' ' <"$err")"
        wait "$tpid" 2>/dev/null || true
        rm -f "$err"
        return 1
    fi

    trace "[$cfg/$pl] nios2-download -r -g $elf"
    rc=0
    nios2-download -r -g "$elf" >>"$TRACE" 2>&1 || rc=$?
    if [ "$rc" -ne 0 ]; then
        trace "[$cfg/$pl] FAILED nios2-download (exit $rc)"
        stop_terminal "$tpid"
        rm -f "$err"
        return 1
    fi

    start_time=$SECONDS
    while ! grep -q "MEASUREMENT_END" "$log" 2>/dev/null; do
        if ! kill -0 "$tpid" 2>/dev/null; then
            trace "[$cfg/$pl] nios2-terminal exited before MEASUREMENT_END"
            break
        fi
        if [ $((SECONDS - start_time)) -ge "$TIMEOUT_SECONDS" ]; then
            trace "[$cfg/$pl] timed out (${TIMEOUT_SECONDS} s) before MEASUREMENT_END"
            break
        fi
        sleep 0.5
    done
    stop_terminal "$tpid"
    cat "$err" >>"$TRACE" 2>/dev/null || true
    rm -f "$err"

    if valid_log "$cfg" "$pl" "$log"; then
        trace "[$cfg/$pl run $k] OK after $((SECONDS - start_time)) s : $log"
        return 0
    fi
    trace "[$cfg/$pl run $k] invalid log (start/end pair, CPU or placement)"
    return 1
}

run_campaign() {
    check_required_cmds quartus_pgm nios2-download nios2-terminal jtagconfig setsid
    mkdir -p "$RESULT_DIR"

    # Advance controls: unique JTAG target and files present.
    local cfg pl k
    trace "=== Square-root benchmark : configs=[$CONFIGS] placements=[$PLACEMENTS] runs=[$(echo $RUNS)] ==="
    local jtag_info
    jtag_info="$(jtagconfig 2>&1 || true)"
    printf '%s\n' "$jtag_info" | tee -a "$TRACE" >&2
    if ! printf '%s\n' "$jtag_info" | grep -qE "EP2C(15|20)"; then
        echo "ERROR: jtagconfig did not detect an EP2C20 FPGA. Check the DE1 connection." >&2
        exit 1
    fi
    for cfg in $CONFIGS; do
        [ -s "$(sof_path "$cfg")" ] || { echo "ERROR: SOF not found : $(sof_path "$cfg")" >&2; exit 1; }
        for pl in $PLACEMENTS; do
            [ -s "$(elf_path "$cfg" "$pl")" ] || { echo "ERROR: ELF not found : $(elf_path "$cfg" "$pl")" >&2; exit 1; }
        done
    done

    local trial ok success_count=0 failure_count=0
    for k in $RUNS; do
        for cfg in $CONFIGS; do
            for pl in $PLACEMENTS; do
                ok=0
                for trial in $(seq 1 "$MAX_ATTEMPTS"); do
                    if measure_once "$cfg" "$pl" "$k" "$trial"; then
                        ok=1
                        break
                    fi
                    # Incomplete log kept for traceability.
                    local j
                    j="$(log_path "$cfg" "$pl" "$k")"
                    if [ -f "$j" ]; then
                        mv -f "$j" "${j%.log}.failed_${trial}.log"
                    fi
                done
                if [ "$ok" -eq 1 ]; then
                    success_count=$((success_count + 1))
                else
                    failure_count=$((failure_count + 1))
                    trace "[$cfg/$pl run $k] stopped after $MAX_ATTEMPTS attempts"
                fi
            done
        done
    done
    trace "=== Campaign complete: $success_count completed, $failure_count failed ==="
    [ "$failure_count" -eq 0 ]
}

# ------------------------------------------------------------------------------
# Journal Analysis (no JTAG)
# ------------------------------------------------------------------------------

# <log> <key> value: last value of the key (returns to cart ignored).
value() {
    tr -d '\r' <"$1" | LC_ALL=C awk -F= -v k="$2" '$1 == k { v = $2 } END { print v }'
}

expected_cpu() {
    case "$1" in
        nios2e)                  echo "tiny 0 0" ;;
        nios2s_icache_512)  echo "small 512 0" ;;
        nios2s_icache_2k)   echo "small 2048 0" ;;
        nios2f_caches_512)       echo "fast 512 512" ;;
        nios2f_caches_2k)        echo "fast 2048 2048" ;;
    esac
}

# Expected memory region of call_isqrt (hexadecimal address prefix).
expected_address() {
    case "$1" in
        onchip) echo "0x008" ;;
        sram)   echo "0x000" ;;
        sdram)  echo "0x018" ;;
    esac
}

analyze() {
    # A partial selection (unit trial) does not overwrite the complete tables.
    local suffix=""
    if [ -n "$ONLY_CFG$ONLY_PLACEMENT$ONLY_RUN" ]; then suffix="_partial"; fi
    local raw_table="$RESULT_DIR/benchmark_runs${suffix}.tsv"
    local check_table="$RESULT_DIR/benchmark_log_checks${suffix}.tsv"
    local summary_table="$RESULT_DIR/benchmark_summary${suffix}.tsv"
    local cfg pl k j logs_read=0 invalid_logs=0 expected_impl expected_i expected_d prefix
    local start end_count key zero=0 impl ic dc adr matches

    mkdir -p "$RESULT_DIR"
    printf 'project\tplacement\trun\tbegin_markers\tend_markers\tcpu_matches\taddress_matches\tflags_clear\tfrequencies_match\tverdict\n' >"$check_table"
    printf 'project\tplacement\trun\tcpu_impl\tcpu_icache\tcpu_dcache\tcpu_frequency\twith_call_cycles\twithout_call_cycles\tclear_only_cycles\tdirect_read_mean\thal_read_mean\tread_method\n' >"$raw_table"

    for k in $RUNS; do
        for cfg in $CONFIGS; do
            for pl in $PLACEMENTS; do
                j="$(log_path "$cfg" "$pl" "$k")"
                if [ ! -s "$j" ]; then
                    printf '%s\t%s\t%s\tabsent\tabsent\t-\t-\t-\t-\tKO\n' "$cfg" "$pl" "$k" >>"$check_table"
                    invalid_logs=$((invalid_logs + 1))
                    continue
                fi
                logs_read=$((logs_read + 1))
                start="$(tr -d '\r' <"$j" | grep -c '^MEASUREMENT_BEGIN$' || true)"
                end_count="$(tr -d '\r' <"$j" | grep -c '^MEASUREMENT_END$' || true)"
                read -r expected_impl expected_i expected_d <<<"$(expected_cpu "$cfg")"
                impl="$(value "$j" cpu_impl)"; ic="$(value "$j" cpu_icache)"; dc="$(value "$j" cpu_dcache)"
                matches=0
                [ "$impl" = "$expected_impl" ] && [ "$ic" = "$expected_i" ] && [ "$dc" = "$expected_d" ] && matches=1
                adr="$(value "$j" kernel_address)"
                prefix="$(expected_address "$pl")"
                local adr_ok=0
                case "$adr" in "$prefix"*) adr_ok=1 ;; esac
                zero=1
                for key in input_table_errors with_call_errors without_call_errors \
                           read_timeout with_call_timeout without_call_timeout clear_only_timeout; do
                    [ "$(value "$j" "$key")" = "0" ] || zero=0
                done
                local freq_ok=1
                for key in cpu_frequency timer_frequency timestamp_frequency; do
                    [ "$(value "$j" "$key")" = "$EXPECTED_FREQUENCY" ] || freq_ok=0
                done
                local nbr_ok=0
                [ "$(value "$j" root_count)" = "$ROOT_COUNT" ] && nbr_ok=1
                local verdict=OK
                if [ "$start" -ne 1 ] || [ "$end_count" -ne 1 ] || [ "$matches" -ne 1 ] || [ "$adr_ok" -ne 1 ] \
                   || [ "$zero" -ne 1 ] || [ "$freq_ok" -ne 1 ] || [ "$nbr_ok" -ne 1 ]; then
                    verdict=KO
                    invalid_logs=$((invalid_logs + 1))
                fi
                printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$cfg" "$pl" "$k" "$start" "$end_count" \
                    "$matches" "$adr_ok" "$zero" "$freq_ok" "$verdict" >>"$check_table"
                printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$cfg" "$pl" "$k" \
                    "$impl" "$ic" "$dc" "$(value "$j" cpu_frequency)" \
                    "$(value "$j" with_call_cycles)" "$(value "$j" without_call_cycles)" \
                    "$(value "$j" clear_only_cycles)" \
                    "$(value "$j" direct_read_mean)" "$(value "$j" hal_read_mean)" \
                    "$(value "$j" read_method)" >>"$raw_table"
            done
        done
    done

    # Summary per configuration and placement: mean of the runs, time per
    # root (total / 20,000) in cycles and ns, relative difference between runs
    # 1 and 2: |p1 - p2| / p1 x 100.
    LC_ALL=C awk -F'\t' -v OFS='\t' -v nr="$ROOT_COUNT" '
    NR == 1 { next }
    {
        key = $1 SUBSEP $2
        if (!(key in seen)) { seen[key] = 1; row_order[++n] = key; proj[key] = $1; plc[key] = $2 }
        p = $3
        freq[key] = $7
        ca[key, p] = $8; sa[key, p] = $9; rz[key, p] = $10
        ld[key, p] = $11; hal[key, p] = $12; ch[key, p] = $13
        if (p > np) np = p
    }
    function relative_delta(a, b) { return (a == 0) ? 0 : (a > b ? a - b : b - a) * 100 / a }
    END {
        print "project", "placement", "cpu_frequency",
              "with_call_cycles_run1", "with_call_cycles_run2", "with_call_delta_pct",
              "without_call_cycles_run1", "without_call_cycles_run2", "without_call_delta_pct",
              "clear_only_cycles_run1", "clear_only_cycles_run2", "clear_only_delta_pct",
              "with_call_cycles_per_root", "with_call_ns_per_root",
              "without_call_cycles_per_root", "without_call_ns_per_root",
              "clear_only_cycles_per_root", "clear_only_ns_per_root",
              "direct_read_mean_run1", "direct_read_mean_run2", "hal_read_mean_run1", "hal_read_mean_run2",
              "read_method_run1", "read_method_run2", "one_pct_check"
        for (i = 1; i <= n; i++) {
            c = row_order[i]
            a1 = ca[c, 1]; a2 = ca[c, 2]; b1 = sa[c, 1]; b2 = sa[c, 2]; z1 = rz[c, 1]; z2 = rz[c, 2]
            ea = relative_delta(a1, a2); eb = relative_delta(b1, b2); ez = relative_delta(z1, z2)
            ma = (a1 + a2) / 2; mb = (b1 + b2) / 2; mz = (z1 + z2) / 2
            ns = 1e9 / freq[c]
            ok = (ea <= 1 && eb <= 1 && ez <= 1 && a1 != "" && a2 != "") ? "OK" : "CHECK"
            printf "%s\t%s\t%s\t%d\t%d\t%.4f\t%d\t%d\t%.4f\t%d\t%d\t%.4f\t%.2f\t%.2f\t%.2f\t%.2f\t%.2f\t%.2f\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n",
                proj[c], plc[c], freq[c],
                a1, a2, ea, b1, b2, eb, z1, z2, ez,
                ma / nr, ma / nr * ns, mb / nr, mb / nr * ns, mz / nr, mz / nr * ns,
                ld[c, 1], ld[c, 2], hal[c, 1], hal[c, 2], ch[c, 1], ch[c, 2], ok
        }
    }' "$raw_table" >"$summary_table"

    echo "Logs read: $logs_read, invalid logs: $invalid_logs"
    echo "Tables: $check_table"
    echo "           $raw_table"
    echo "           $summary_table"
    [ "$invalid_logs" -eq 0 ]
}

# ------------------------------------------------------------------------------

if [ "$ANALYZE_ONLY" -eq 1 ]; then
    analyze
    exit $?
fi

rc=0
run_campaign || rc=$?
analyze || rc=$?
exit "$rc"
