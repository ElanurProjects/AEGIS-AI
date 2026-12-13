import ctypes
from pathlib import Path

lib_path = Path("cloud/native/libaegis_threat.so").resolve()
lib = ctypes.CDLL(str(lib_path))

add = lib.aegis_cloud_add_record_sysv
add.argtypes = [ctypes.c_void_p]
add.restype = ctypes.c_uint64

record = (ctypes.c_ubyte * 16)()
record[0] = 1
record[8] = 0
record[9] = 1
record[10] = 0

result = add(ctypes.cast(record, ctypes.c_void_p))

print("NASM DATASET ADAPTER:", "CALLED")
print("RETURN VALUE:", result)
print("RECORD:", list(record))
