import ctypes
import threading
from pathlib import Path


class LinuxUCIPhishingBridge:
    FEATURE_COUNT = 30
    RECORD_SIZE = 31


    def _refresh_counts(self):
        result = self.lib.aegis_uci_get_counts(self._counts)
        if result != 0:
            raise RuntimeError("NASM counter read failed")
        return self._counts
    def __init__(self):
        self.root = Path(__file__).resolve().parents[1]
        self.library_path = self.root / "cloud/native/libaegis_uci_linux.so"
        self.mux_library_path = self.root / "cloud/native/libaegis_mux_linux.so"
        self.training_path = (
            self.root
            / "assembly/threat_engine_integration/uci_model/uci_train.bin"
        )
        self.lock = threading.RLock()
        self.lib = None
        self.mux = None
        self.mux_ready = False
        self.ready = False
        self.error = None

        self._load_and_train()

    def _load_and_train(self):
        try:
            if not self.library_path.is_file():
                raise FileNotFoundError(self.library_path)
            if not self.training_path.is_file():
                raise FileNotFoundError(self.training_path)

            if not self.mux_library_path.is_file():
                raise FileNotFoundError(self.mux_library_path)

            self.lib = ctypes.CDLL(str(self.library_path))
            self.mux = ctypes.CDLL(str(self.mux_library_path))

            self.mux.aegis_mux_select.argtypes = [
                ctypes.POINTER(ctypes.c_uint64),
                ctypes.c_uint64,
                ctypes.c_uint32,
                ctypes.POINTER(ctypes.c_uint32),
            ]
            self.mux.aegis_mux_select.restype = ctypes.c_uint64
            self.mux_ready = True

            pointer = ctypes.POINTER(ctypes.c_uint8)

            self.lib.aegis_uci_reset.argtypes = []
            self.lib.aegis_uci_reset.restype = None

            self.lib.aegis_uci_train.argtypes = [
                pointer, ctypes.c_int, ctypes.c_int
            ]
            self.lib.aegis_uci_train.restype = ctypes.c_int

            self.lib.aegis_uci_predict.argtypes = [pointer]
            self.lib.aegis_uci_predict.restype = ctypes.c_int

            self.lib.aegis_uci_get_counts.argtypes = [
                ctypes.POINTER(ctypes.c_uint64)
            ]
            self.lib.aegis_uci_get_counts.restype = ctypes.c_int
            self._counts = (ctypes.c_uint64 * 3)()

            blob = self.training_path.read_bytes()
            if len(blob) % self.RECORD_SIZE:
                raise ValueError("Invalid UCI training binary size")

            records = len(blob) // self.RECORD_SIZE
            if records != 7739:
                raise ValueError(f"Expected 7739 records, got {records}")

            with self.lock:
                self.lib.aegis_uci_reset()

                for i in range(records):
                    offset = i * self.RECORD_SIZE
                    features = (ctypes.c_uint8 * 30).from_buffer_copy(
                        blob[offset:offset + 30]
                    )
                    label = blob[offset + 30]

                    if label not in (0, 1):
                        raise ValueError(f"Invalid label at record {i}")

                    result = self.lib.aegis_uci_train(features, label, 0)
                    if result != 0:
                        raise RuntimeError(
                            f"NASM training failed at record {i}: {result}"
                        )

                if self._refresh_counts()[0] != records:
                    raise RuntimeError("Training counter mismatch")

            self.ready = True
            self.error = None

        except Exception as exc:
            self.ready = False
            self.error = str(exc)

    def status(self):
        if not self.ready:
            return {
                "available": False,
                "status": "NOT_READY",
                "error": self.error,
            }

        return {
            "available": True,
            "status": "TRAINED",
            "engine": "NASM x86-64 ELF64",
            "training_records": self._refresh_counts()[0],
            "phishing_records": self._refresh_counts()[1],
            "legitimate_records": self._refresh_counts()[2],
            "feature_count": self.FEATURE_COUNT,
            "mux_available": self.mux_ready,
            "mux_engine": "NASM x86-64 ELF64",
        }

    def predict(self, features):
        if not self.ready:
            raise RuntimeError(self.error or "Linux UCI engine unavailable")

        if not isinstance(features, (list, tuple)):
            raise ValueError("Features must be a list")

        if len(features) != self.FEATURE_COUNT:
            raise ValueError("Exactly 30 features are required")

        if any(type(value) is not int or value not in (0, 1, 2)
               for value in features):
            raise ValueError("Each feature must be integer 0, 1, or 2")

        vector = (ctypes.c_uint8 * self.FEATURE_COUNT)(*features)

        if not self.mux_ready or self.mux is None:
            raise RuntimeError("NASM MUX selector is unavailable")

        candidates = (ctypes.c_uint64 * 3)(1, 2, 3)
        mux_status = ctypes.c_uint32(99)

        with self.lock:
            selected_path = self.mux.aegis_mux_select(
                candidates, 3, 2, ctypes.byref(mux_status)
            )
            if mux_status.value != 0 or selected_path != 3:
                raise RuntimeError("NASM MUX failed to select UCI path")

            result = self.lib.aegis_uci_predict(vector)

        if result not in (0, 1):
            raise RuntimeError(f"NASM prediction error: {result}")

        return {
            "available": True,
            "prediction": result,
            "label": "PHISHING" if result == 0 else "LEGITIMATE",
            "engine": "NASM x86-64 ELF64",
            "feature_count": self.FEATURE_COUNT,
            "mux": {
                "engine": "NASM x86-64 ELF64",
                "selector": 2,
                "selected_path": selected_path,
                "path_name": "UCI_PHISHING_30_FEATURE",
                "status": mux_status.value,
            },
        }
