#!/bin/bash
set -e
ROOT="/mnt/c/Users/Honor/PycharmProjects/PythonProject1"
LINUX="$ROOT/assembly/threat_engine_integration/uci_model/linux"
OUT="$ROOT/cloud/native"

cd "$LINUX"

gcc -shared -fPIC -Wl,-Bsymbolic -Wl,-z,noexecstack \
    -o "$OUT/libaegis_uci_linux.so" \
    state.o train.o reset.o log2.o predict.o

file "$OUT/libaegis_uci_linux.so"
readelf -h "$OUT/libaegis_uci_linux.so" | grep -E 'Class:|Machine:|Type:'
echo "[PASS] LINUX ELF64 LINK"
