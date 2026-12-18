import ctypes
from pathlib import Path

path = Path("/mnt/c/Users/Honor/PycharmProjects/PythonProject1/cloud/native/libaegis_mux_linux.so")
lib = ctypes.CDLL(str(path))

fn = lib.aegis_mux_select
fn.argtypes = [
    ctypes.POINTER(ctypes.c_uint64),
    ctypes.c_uint64,
    ctypes.c_uint32,
    ctypes.POINTER(ctypes.c_uint32)
]
fn.restype = ctypes.c_uint64

candidates = (ctypes.c_uint64 * 3)(1, 2, 3)

for selector, expected in enumerate((1, 2, 3)):
    status = ctypes.c_uint32(99)
    actual = fn(candidates, 3, selector, ctypes.byref(status))
    assert (actual, status.value) == (expected, 0)
    print(f"[PASS] selector={selector} path={actual}")

status = ctypes.c_uint32(0)
actual = fn(candidates, 3, 3, ctypes.byref(status))
assert actual == 0 and status.value == 1
print("[PASS] invalid selector rejected")
print("[PASS] TASK 28.2 MUX RUNTIME")
