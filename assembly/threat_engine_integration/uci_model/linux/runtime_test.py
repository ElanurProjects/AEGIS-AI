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

training_count = ctypes.c_uint64.in_dll(lib, "aegis_uci_training_count")
phishing_count = ctypes.c_uint64.in_dll(lib, "aegis_uci_phishing_count")
legitimate_count = ctypes.c_uint64.in_dll(lib, "aegis_uci_legitimate_count")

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

assert training_count.value == 7739
assert phishing_count.value + legitimate_count.value == 7739

print("[PASS] TRAINING:", training_count.value)
print("[INFO] PHISHING:", phishing_count.value)
print("[INFO] LEGITIMATE:", legitimate_count.value)

tested = 0
for i in range(10):
    offset = i * 31
    features = (ctypes.c_uint8 * 30).from_buffer_copy(blob[offset:offset+30])
    prediction = lib.aegis_uci_predict(features)
    assert prediction in (0, 1), f"Invalid prediction: {prediction}"
    tested += 1

print("[PASS] PREDICTION TESTS:", tested)
print("[PASS] LINUX NASM RUNTIME")
