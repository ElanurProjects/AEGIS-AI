import ctypes
import threading
from pathlib import Path


class LinuxLogicBridge:
    def __init__(self):
        root = Path(__file__).resolve().parents[1]
        path = root / "cloud/native/libaegis_logic_linux.so"
        self.lock = threading.RLock()
        self.lib = ctypes.CDLL(str(path))

        self.lib.aegis_half_adder.argtypes = [
            ctypes.c_uint64, ctypes.c_uint64
        ]
        self.lib.aegis_half_adder.restype = ctypes.c_uint32

        self.lib.aegis_full_adder.argtypes = [
            ctypes.c_uint64, ctypes.c_uint64, ctypes.c_uint64
        ]
        self.lib.aegis_full_adder.restype = ctypes.c_uint32

    @staticmethod
    def _validate(*values):
        if any(type(v) is not int or v not in (0, 1) for v in values):
            raise ValueError("Adder inputs must be integer 0 or 1.")

    @staticmethod
    def _decode(packed):
        if packed == 0xFFFFFFFF:
            raise ValueError("NASM rejected invalid adder input.")
        return {"sum": packed & 1, "carry": (packed >> 1) & 1}

    def half_adder(self, a, b):
        self._validate(a, b)
        with self.lock:
            return self._decode(self.lib.aegis_half_adder(a, b))

    def full_adder(self, a, b, carry_in):
        self._validate(a, b, carry_in)
        with self.lock:
            return self._decode(
                self.lib.aegis_full_adder(a, b, carry_in)
            )

    def status(self):
        return {
            "available": True,
            "engine": "NASM x86-64 ELF64",
            "operations": ["HALF_ADDER", "FULL_ADDER"],
            "abi": "System V AMD64"
        }
