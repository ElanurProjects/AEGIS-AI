#!/bin/bash
set -e
ROOT="/mnt/c/Users/Honor/PycharmProjects/PythonProject1"
SRC="$ROOT/assembly/threat_engine_integration/uci_model"
LINUX="$SRC/linux"
OUT="$ROOT/cloud/native"

cd "$LINUX"
echo "[INFO] NASM: $(nasm -v)"
echo "[INFO] GCC: $(gcc --version | head -1)"

for f in state train reset log2 predict; do
    echo "[BUILD] $f.asm"
    nasm -f elf64 -I "$SRC/" "$f.asm" -o "$f.o"
done

gcc -shared -fPIC -Wl,-z,noexecstack \
    -o "$OUT/libaegis_uci_linux.so" \
    state.o train.o reset.o log2.o predict.o

file "$OUT/libaegis_uci_linux.so"
readelf -h "$OUT/libaegis_uci_linux.so" | grep -E 'Class:|Machine:|Type:'
echo "[PASS] LINUX ELF64 BUILD"
