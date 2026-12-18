import sys
from pathlib import Path

root = Path("/mnt/c/Users/Honor/PycharmProjects/PythonProject1")
sys.path.insert(0, str(root / "cloud"))

from native_uci_bridge import LinuxUCIPhishingBridge

bridge = LinuxUCIPhishingBridge()
status = bridge.status()

print("[STATUS]", status)
assert status["available"] is True, status
assert status["training_records"] == 7739
assert status["phishing_records"] == 3429
assert status["legitimate_records"] == 4310

result = bridge.predict([0] * 30)
print("[PREDICTION]", result)

assert result["available"] is True
assert result["prediction"] in (0, 1)
assert result["feature_count"] == 30

for invalid in ([0] * 29, [0] * 29 + [3]):
    try:
        bridge.predict(invalid)
        raise AssertionError("Invalid feature vector was accepted")
    except ValueError:
        pass

print("[PASS] BRIDGE TRAINING")
print("[PASS] BRIDGE PREDICTION")
print("[PASS] INPUT VALIDATION")
print("[PASS] TASK 25 RUNTIME")
