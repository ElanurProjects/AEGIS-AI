import ctypes
from pathlib import Path

_LIB = Path(__file__).resolve().parent / "native" / "libaegis_optimization_linux.so"
_lib = ctypes.CDLL(str(_LIB))

_select = _lib.aegis_opt_select
_select.argtypes = [ctypes.c_uint64, ctypes.c_uint64, ctypes.c_uint64]
_select.restype = ctypes.c_uint64

_sum = _lib.aegis_opt_sum
_sum.argtypes = [
    ctypes.POINTER(ctypes.c_uint64),
    ctypes.c_uint64,
    ctypes.c_uint64,
]
_sum.restype = ctypes.c_uint64

_memory = _lib.aegis_opt_memory
_memory.argtypes = [ctypes.c_uint64, ctypes.c_uint64]
_memory.restype = ctypes.c_uint64

MODES = {
    0: "LOW_LATENCY",
    1: "BALANCED",
    2: "THROUGHPUT",
}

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

    array_type = ctypes.c_uint64 * len(values)
    array = array_type(*values)
    memory_bytes = _memory(len(values), 8)
    mode = int(_select(len(values), memory_bytes, energy_budget))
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
