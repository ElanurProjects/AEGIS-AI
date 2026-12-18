import ctypes
import time
from pathlib import Path

class NativeMetrics:
    def __init__(self):
        path = Path(__file__).parent / "native" / "libaegis_metrics_linux.so"
        self.lib = ctypes.CDLL(str(path))
        self.lib.aegis_metrics_sum.argtypes = [
            ctypes.POINTER(ctypes.c_uint64), ctypes.c_uint64
        ]
        self.lib.aegis_metrics_sum.restype = ctypes.c_uint64
        self.lib.aegis_metrics_memory_bytes.argtypes = [
            ctypes.c_uint64, ctypes.c_uint64
        ]
        self.lib.aegis_metrics_memory_bytes.restype = ctypes.c_uint64
        self.lib.aegis_metrics_energy_nj.argtypes = [
            ctypes.c_uint64, ctypes.c_uint64
        ]
        self.lib.aegis_metrics_energy_nj.restype = ctypes.c_uint64

    def analyze(self, values, energy_nj_per_operation=2):
        if not isinstance(values, list) or not values:
            raise ValueError("values must be a non-empty list")
        if len(values) > 100000:
            raise ValueError("maximum 100000 values")
        if any(type(v) is not int or v < 0 or v > 0xFFFFFFFFFFFFFFFF for v in values):
            raise ValueError("values must be uint64 integers")
        if type(energy_nj_per_operation) is not int or not 0 <= energy_nj_per_operation <= 1000000:
            raise ValueError("invalid energy coefficient")

        array_type = ctypes.c_uint64 * len(values)
        array = array_type(*values)

        start = time.perf_counter_ns()
        total = self.lib.aegis_metrics_sum(array, len(values))
        elapsed = time.perf_counter_ns() - start

        memory_bytes = self.lib.aegis_metrics_memory_bytes(len(values), 8)
        energy_nj = self.lib.aegis_metrics_energy_nj(
            len(values), energy_nj_per_operation
        )

        return {
            "engine": "NASM x86-64 ELF64",
            "operation_count": len(values),
            "total": total,
            "cpu_time_ns": elapsed,
            "memory_bytes": memory_bytes,
            "estimated_energy_nj": energy_nj,
            "energy_model": "operation-count estimate; not hardware sensor data"
        }
