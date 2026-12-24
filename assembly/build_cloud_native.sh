#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
NATIVE="$ROOT/cloud/native"
UCI="$ROOT/assembly/threat_engine_integration/uci_model"
ULINUX="$UCI/linux"

mkdir -p "$NATIVE"
command -v nasm >/dev/null
command -v gcc >/dev/null

build_one() {
    local src="$1"
    local obj="$2"
    local out="$3"
    nasm -f elf64 "$src" -o "$obj"
    ld -shared -z noexecstack "$obj" -o "$out"
    readelf -h "$out" | grep -q "ELF64"
    echo "[PASS] $(basename "$out")"
}

build_one "$ROOT/assembly/logic_lab/linux/adder.asm" \
    /tmp/aegis_adder.o "$NATIVE/libaegis_logic_linux.so"

build_one "$ROOT/assembly/logic_lab/linux/databus.asm" \
    /tmp/aegis_databus.o "$NATIVE/libaegis_databus_linux.so"

build_one "$ROOT/assembly/logic_lab/linux/smt.asm" \
    /tmp/aegis_smt.o "$NATIVE/libaegis_smt_linux.so"

build_one "$ROOT/assembly/metrics_lab/linux/metrics.asm" \
    /tmp/aegis_metrics.o "$NATIVE/libaegis_metrics_linux.so"

build_one "$ROOT/assembly/optimization_lab/linux/optimization.asm" \
    /tmp/aegis_optimization.o "$NATIVE/libaegis_optimization_linux.so"

for module in state train reset log2 predict; do
    nasm -f elf64 -I "$UCI/" "$ULINUX/$module.asm" \
        -o "/tmp/aegis_uci_${module}.o"
done

ld -shared -z noexecstack \
    -o "$NATIVE/libaegis_uci_linux.so" \
    /tmp/aegis_uci_state.o \
    /tmp/aegis_uci_train.o \
    /tmp/aegis_uci_reset.o \
    /tmp/aegis_uci_log2.o \
    /tmp/aegis_uci_predict.o

nasm -f elf64 "$ULINUX/mux.asm" -o /tmp/aegis_mux.o
ld -shared -z noexecstack /tmp/aegis_mux.o \
    -o "$NATIVE/libaegis_mux_linux.so"


# Threat engine: original NASM routines retain Windows ABI internally.
# SysV entry points are exported by linux_abi_bridge.asm.
THREAT="$ROOT/assembly/threat_engine_integration"
THREAT_OBJ=/tmp/aegis_threat_objects
mkdir -p "$THREAT_OBJ"

for src in \
    threat_model.asm \
    threat_training_data.asm \
    probability_ratio.asm \
    fixed_log2.asm \
    exp2_negative.asm \
    probability_from_delta.asm \
    naive_bayes_log.asm \
    threat_classifier.asm \
    threat_probability_api.asm \
    probability_policy.asm; do
    nasm -f elf64 "$THREAT/$src" -o "$THREAT_OBJ/${src%.asm}.o"
done

nasm -f elf64 "$THREAT/linux_abi_bridge.asm" \
    -o "$THREAT_OBJ/linux_abi_bridge.o"

ld -shared -Bsymbolic -z noexecstack \
    -o "$NATIVE/libaegis_threat_linux.so" \
    "$THREAT_OBJ/"*.o

readelf -h "$NATIVE/libaegis_threat_linux.so" | grep -q ELF64
echo "[PASS] ELF64 libaegis_threat_linux.so"

for lib in \
    "$NATIVE/libaegis_logic_linux.so" \
    "$NATIVE/libaegis_databus_linux.so" \
    "$NATIVE/libaegis_smt_linux.so" \
    "$NATIVE/libaegis_metrics_linux.so" \
    "$NATIVE/libaegis_optimization_linux.so" \
    "$NATIVE/libaegis_uci_linux.so" \
    "$NATIVE/libaegis_mux_linux.so" \
    "$NATIVE/libaegis_threat_linux.so"; do
    readelf -h "$lib" | grep -q "ELF64"
    echo "[PASS] ELF64 $(basename "$lib")"
done

echo "[PASS] TASK 83 NASM CLOUD BUILD"
