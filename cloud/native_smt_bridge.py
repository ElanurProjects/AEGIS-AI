import ctypes
from pathlib import Path

class NativeSMT:
    def __init__(self):
        path = Path(__file__).resolve().parent / "native" / "libaegis_smt_linux.so"
        self.lib = ctypes.CDLL(str(path))
        u64 = ctypes.c_uint64
        self.lib.aegis_workload_sum.argtypes = [ctypes.POINTER(u64), u64]
        self.lib.aegis_workload_sum.restype = u64
        self.lib.aegis_smt_distribute.argtypes = [
            ctypes.POINTER(u64), u64,
            ctypes.POINTER(u64), ctypes.POINTER(u64),
            ctypes.POINTER(u64)
        ]
        self.lib.aegis_smt_distribute.restype = ctypes.c_uint32

    def run(self, tasks):
        if not isinstance(tasks, (list, tuple)) or not tasks:
            raise ValueError("tasks must be a non-empty sequence")
        if len(tasks) > 100000:
            raise ValueError("too many tasks")
        values = []
        for item in tasks:
            if isinstance(item, bool) or not isinstance(item, int) or not 0 <= item <= 0xFFFFFFFFFFFFFFFF:
                raise ValueError("task weights must be uint64 integers")
            values.append(item)

        u64 = ctypes.c_uint64
        n = len(values)
        source = (u64 * n)(*values)
        lane0, lane1 = (u64 * n)(), (u64 * n)()
        counts = (u64 * 2)()

        total = int(self.lib.aegis_workload_sum(source, n))
        status = self.lib.aegis_smt_distribute(source, n, lane0, lane1, counts)
        if status:
            raise RuntimeError("NASM SMT scheduler rejected input")

        a, b = int(counts[0]), int(counts[1])
        return {
            "task_count": n,
            "total_work": total,
            "lane0": list(lane0[:a]),
            "lane1": list(lane1[:b]),
            "lane0_count": a,
            "lane1_count": b,
            "lane0_load": sum(lane0[:a]),
            "lane1_load": sum(lane1[:b]),
            "smt_enabled": True,
        }
