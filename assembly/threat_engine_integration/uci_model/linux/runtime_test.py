import ctypes
from pathlib import Path

root = Path("/mnt/c/Users/Honor/PycharmProjects/PythonProject1")
so = root / "cloud/native/libaegis_uci_linux.so"
data_file = root / "assembly/threat_engine_integration/uci_model/uci_train.bin"

lib = ctypes.CDLL(str(so))

U8P = ctypes.POINTER(ctypes.c_uint8)

lib.aegis_uci_reset.argtypes = []
lib.aegis_uci_reset.restype = None

lib.aegis_uci_train.argtypes = [U8P, ctypes.c_int, ctypes.c_int]
lib.aegis_uci_train.restype = ctypes.c_int

lib.aegis_uci_predict.argtypes = [U8P]
lib.aegis_uci_predict.restype = ctypes.c_int

lib.aegis_uci_get_counts.argtypes = [ctypes.POINTER(ctypes.c_uint64)]
lib.aegis_uci_get_counts.restype = ctypes.c_int
counts = (ctypes.c_uint64 * 3)()

blob = data_file.read_bytes()
assert len(blob) % 31 == 0, f"Invalid binary size: {len(blob)}"
records = len(blob) // 31
assert records == 7739, f"Expected 7739 records, got {records}"

lib.aegis_uci_reset()

for i in range(records):
    offset = i * 31
    features = (ctypes.c_uint8 * 30).from_buffer_copy(blob[offset:offset+30])
    label = blob[offset+30]
    assert label in (0, 1), f"Invalid label at record {i}: {label}"
    result = lib.aegis_uci_train(features, label, 0)
    assert result == 0, f"Train failed at record {i}: code={result}"

assert lib.aegis_uci_get_counts(counts) == 0
assert counts[0] == 7739
assert counts[1] + counts[2] == 7739

print("[PASS] TRAINING:", counts[0])
print("[INFO] PHISHING:", counts[1])
print("[INFO] LEGITIMATE:", counts[2])

tested = 0
for i in range(10):
    offset = i * 31
    features = (ctypes.c_uint8 * 30).from_buffer_copy(blob[offset:offset+30])
    prediction = lib.aegis_uci_predict(features)
    assert prediction in (0, 1), f"Invalid prediction: {prediction}"
    tested += 1

print("[PASS] PREDICTION TESTS:", tested)
print("[PASS] LINUX NASM RUNTIME")

