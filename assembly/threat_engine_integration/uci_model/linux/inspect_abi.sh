#!/bin/bash
set -e
ROOT="/mnt/c/Users/Honor/PycharmProjects/PythonProject1"
SO="$ROOT/cloud/native/libaegis_uci_linux.so"
SRC="$ROOT/assembly/threat_engine_integration/uci_model/linux"

echo "========== EXPORTED SYMBOLS =========="
nm -D --defined-only "$SO" | grep aegis_uci

echo "========== TRAIN ABI =========="
grep -n -A100 "aegis_uci_train:" "$SRC/train.asm"

echo "========== PREDICT ABI =========="
grep -n -A15 "aegis_uci_predict:" "$SRC/predict.asm"

echo "[PASS] ABI INSPECTION"
