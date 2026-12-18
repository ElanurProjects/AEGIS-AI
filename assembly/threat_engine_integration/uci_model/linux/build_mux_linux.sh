#!/bin/bash
set -euo pipefail

ROOT="/mnt/c/Users/Honor/PycharmProjects/PythonProject1"
SRC="$ROOT/assembly/threat_engine_integration/uci_model/linux"
OUT="$ROOT/cloud/native"

mkdir -p "$OUT"

nasm -f elf64 "$SRC/mux.asm" -o "$SRC/mux.o"
gcc -shared -o "$OUT/libaegis_mux_linux.so" "$SRC/mux.o"

file "$OUT/libaegis_mux_linux.so"
