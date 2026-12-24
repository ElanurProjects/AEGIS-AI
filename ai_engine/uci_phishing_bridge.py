import ctypes
import os
import threading
from pathlib import Path


class UCIPhishingBridge:
    FEATURE_COUNT = 30
    RECORD_SIZE = 31
    PHISHING = 0
    LEGITIMATE = 1

    def __init__(self, dll_path=None, training_file=None):
        root = Path(__file__).resolve().parents[1]
        model_dir = root / "assembly" / "threat_engine_integration" / "uci_model"
        native_dir = root / "cloud" / "native"

        if os.name == "nt":
            self.dll_path = Path(
                dll_path or model_dir / "aegis_uci_model.dll"
            ).resolve()
            self.training_file = Path(
                training_file or model_dir / "uci_train.bin"
            ).resolve()
            self.dll = ctypes.WinDLL(str(self.dll_path))
        else:
            self.dll_path = Path(
                dll_path or native_dir / "libaegis_uci_linux.so"
            ).resolve()
            self.training_file = Path(
                training_file or model_dir / "uci_train.bin"
            ).resolve()
            self.dll = ctypes.CDLL(str(self.dll_path))

        self.lock = threading.RLock()

        self._reset = self.dll.aegis_uci_reset
        self._reset.argtypes = []
        self._reset.restype = ctypes.c_int32

        self._train = self.dll.aegis_uci_train
        self._train.argtypes = [
            ctypes.POINTER(ctypes.c_uint8),
            ctypes.c_int32,
            ctypes.c_int32,
        ]
        self._train.restype = ctypes.c_int32

        self._predict = self.dll.aegis_uci_predict
        self._predict.argtypes = [ctypes.POINTER(ctypes.c_uint8)]
        self._predict.restype = ctypes.c_int32

        if os.name == "nt":
            self._training_count = ctypes.c_uint64.in_dll(
                self.dll, "aegis_uci_training_count"
            )
            self._phishing_count = ctypes.c_uint64.in_dll(
                self.dll, "aegis_uci_phishing_count"
            )
            self._legitimate_count = ctypes.c_uint64.in_dll(
                self.dll, "aegis_uci_legitimate_count"
            )
            self._get_counts = None
        else:
            self._get_counts = self.dll.aegis_uci_get_counts
            self._get_counts.argtypes = [
                ctypes.POINTER(ctypes.c_uint64)
            ]
            self._get_counts.restype = ctypes.c_int32

    def _counts(self):
        if self._get_counts is not None:
            values = (ctypes.c_uint64 * 3)()
            if self._get_counts(values) != 0:
                raise RuntimeError("NASM UCI count retrieval failed.")
            return tuple(int(v) for v in values)

        return (
            int(self._training_count.value),
            int(self._phishing_count.value),
            int(self._legitimate_count.value),
        )

    def train_from_file(self):
        if not self.training_file.is_file():
            raise FileNotFoundError(str(self.training_file))

        blob = self.training_file.read_bytes()
        if not blob or len(blob) % self.RECORD_SIZE:
            raise ValueError("Invalid UCI training binary.")

        with self.lock:
            if self._reset() != 0:
                raise RuntimeError("NASM model reset failed.")

            for offset in range(0, len(blob), self.RECORD_SIZE):
                record = blob[offset:offset + self.RECORD_SIZE]
                features = (ctypes.c_uint8 * 30)(*record[:30])
                label = record[30]

                if label not in (self.PHISHING, self.LEGITIMATE):
                    raise ValueError("Invalid UCI class label.")

                status = self._train(features, int(label), 0)
                if status != 0:
                    raise RuntimeError(
                        f"NASM training rejected record {offset // 31}: {status}"
                    )

            total, phishing, legitimate = self._counts()

            if total != len(blob) // self.RECORD_SIZE:
                raise RuntimeError("NASM training count mismatch.")

            return {
                "loaded": True,
                "engine": "NASM x86-64 UCI 30-feature model",
                "training_records": total,
                "phishing_records": phishing,
                "legitimate_records": legitimate,
                "feature_count": self.FEATURE_COUNT,
            }

    def predict(self, features):
        if not isinstance(features, (list, tuple)) or len(features) != 30:
            raise ValueError("Exactly 30 UCI feature values are required.")

        values = []
        for value in features:
            if isinstance(value, bool) or not isinstance(value, int):
                raise ValueError("Feature values must be integers 0, 1, or 2.")
            if value not in (0, 1, 2):
                raise ValueError("Feature values must be 0, 1, or 2.")
            values.append(value)

        with self.lock:
            total, _, _ = self._counts()
            if total == 0:
                raise RuntimeError("UCI model is not trained.")

            vector = (ctypes.c_uint8 * 30)(*values)
            decision = int(self._predict(vector))

        if decision not in (self.PHISHING, self.LEGITIMATE):
            raise RuntimeError(f"Invalid NASM prediction: {decision}")

        return {
            "decision": "PHISHING" if decision == 0 else "LEGITIMATE",
            "decision_code": decision,
            "engine": "NASM x86-64 UCI 30-feature model",
            "feature_count": self.FEATURE_COUNT,
        }

    def status(self):
        with self.lock:
            total, phishing, legitimate = self._counts()

        return {
            "loaded": True,
            "training_records": total,
            "phishing_records": phishing,
            "legitimate_records": legitimate,
            "classification_ready": (
                total > 0 and phishing > 0 and legitimate > 0
            ),
        }
