import ctypes
import sys
from pathlib import Path

MODES = {
    0: "LOW_LATENCY",
    1: "BALANCED",
    2: "THROUGHPUT",
}

_lib = None
_select = None
_sum = None
_memory = None
_load_error = None


def native_available():
    return sys.platform.startswith("linux") and (
        Path(__file__).resolve().parent / "native" /
        "libaegis_optimization_linux.so"
    ).is_file()


def _load_native():
    global _lib, _select, _sum, _memory, _load_error

    if _lib is not None:
        return

    if not sys.platform.startswith("linux"):
        raise RuntimeError(
            "NASM ELF64 Optimization engine requires Linux. "
            "Windows API mode does not load Linux ELF libraries."
        )

    path = Path(__file__).resolve().parent / "native" / "libaegis_optimization_linux.so"
    if not path.is_file():
        raise RuntimeError(f"Native Optimization library missing: {path}")

    try:
        lib = ctypes.CDLL(str(path))

        select = lib.aegis_opt_select
        select.argtypes = [ctypes.c_uint64, ctypes.c_uint64, ctypes.c_uint64]
        select.restype = ctypes.c_uint64

        sum_fn = lib.aegis_opt_sum
        sum_fn.argtypes = [
            ctypes.POINTER(ctypes.c_uint64),
            ctypes.c_uint64,
            ctypes.c_uint64,
        ]
        sum_fn.restype = ctypes.c_uint64

        memory = lib.aegis_opt_memory
        memory.argtypes = [ctypes.c_uint64, ctypes.c_uint64]
        memory.restype = ctypes.c_uint64

        _lib, _select, _sum, _memory = lib, select, sum_fn, memory
        _load_error = None
    except Exception as exc:
        _load_error = str(exc)
        raise RuntimeError(f"Native Optimization load failed: {exc}") from exc


def analyze(values, energy_budget=0):
    if not isinstance(values, (list, tuple)) or not values:
        raise ValueError("values must be a non-empty list")
    if len(values) > 100000:
        raise ValueError("maximum 100000 values")
    for value in values:
        if isinstance(value, bool) or not isinstance(value, int):
            raise ValueError("values must be integers")
        if value < 0 or value > 0xFFFFFFFFFFFFFFFF:
            raise ValueError("values must be uint64")
    if isinstance(energy_budget, bool) or not isinstance(energy_budget, int):
        raise ValueError("energy_budget must be an integer")
    if energy_budget < 0 or energy_budget > 0xFFFFFFFFFFFFFFFF:
        raise ValueError("energy_budget must be uint64")

    _load_native()

    array_type = ctypes.c_uint64 * len(values)
    array = array_type(*values)
    memory_bytes = _memory(len(values), 8)
    mode = int(_select(len(values), memory_bytes, energy_budget))
    if mode not in MODES:
        raise RuntimeError(f"NASM returned invalid optimization mode: {mode}")
    total = int(_sum(array, len(values), mode))

    return {
        "engine": "NASM x86-64 ELF64",
        "mode": MODES[mode],
        "selector": mode,
        "operation_count": len(values),
        "total": total,
        "memory_bytes": int(memory_bytes),
        "optimization": "4-way loop unrolling" if mode == 2 else "scalar accumulation",
    }
