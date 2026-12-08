
import time
import platform
import numpy as np


class GPUComputeLab:

    def __init__(self):
        self.torch = None
        self.cuda_available = False
        self.device_name = "CPU ONLY"

        try:
            import torch

            self.torch = torch
            self.cuda_available = torch.cuda.is_available()

            if self.cuda_available:
                self.device_name = torch.cuda.get_device_name(0)

        except ImportError:
            pass

    def system_info(self):
        info = {
            "cpu": platform.processor() or platform.machine(),
            "gpu_available": self.cuda_available,
            "gpu": self.device_name,
            "numpy_version": np.__version__,
            "torch_available": self.torch is not None
        }

        if self.cuda_available:
            info["cuda_version"] = self.torch.version.cuda
            info["gpu_memory"] = (
                self.torch.cuda.get_device_properties(0).total_memory
            )

        return info

    @staticmethod
    def elapsed(function):
        start = time.perf_counter()
        result = function()
        duration = time.perf_counter() - start
        return result, duration

    def vector_test(self, size=1_000_000):
        rng = np.random.default_rng(42)

        a = rng.random(size, dtype=np.float32)
        b = rng.random(size, dtype=np.float32)

        cpu_result, cpu_time = self.elapsed(lambda: a + b)

        result = {
            "operation": "Vector Addition",
            "elements": size,
            "cpu_time_seconds": cpu_time,
            "gpu_available": self.cuda_available
        }

        if self.cuda_available:
            torch = self.torch
            torch.cuda.synchronize()

            # Host-to-device transfer
            (ga, gb), transfer_in = self.elapsed(
                lambda: (
                    torch.from_numpy(a).to("cuda"),
                    torch.from_numpy(b).to("cuda")
                )
            )
            torch.cuda.synchronize()

            # GPU computation
            gpu_result, gpu_time = self.elapsed(lambda: ga + gb)
            torch.cuda.synchronize()

            # Device-to-host transfer
            output, transfer_out = self.elapsed(
                lambda: gpu_result.cpu().numpy()
            )

            result.update({
                "gpu_compute_seconds": gpu_time,
                "gpu_transfer_in_seconds": transfer_in,
                "gpu_transfer_out_seconds": transfer_out,
                "gpu_total_seconds": (
                    transfer_in + gpu_time + transfer_out
                ),
                "results_match": bool(
                    np.allclose(cpu_result, output, rtol=1e-5)
                )
            })

        return result

    def matrix_test(self, size=512):
        rng = np.random.default_rng(42)

        a = rng.random((size, size), dtype=np.float32)
        b = rng.random((size, size), dtype=np.float32)

        cpu_result, cpu_time = self.elapsed(lambda: a @ b)

        result = {
            "operation": "Matrix Multiplication",
            "matrix_size": f"{size}x{size}",
            "cpu_time_seconds": cpu_time,
            "gpu_available": self.cuda_available
        }

        if self.cuda_available:
            torch = self.torch
            torch.cuda.synchronize()

            (ga, gb), transfer_in = self.elapsed(
                lambda: (
                    torch.from_numpy(a).to("cuda"),
                    torch.from_numpy(b).to("cuda")
                )
            )
            torch.cuda.synchronize()

            # Warm-up: CUDA kernel startup is not included in timing
            _ = ga @ gb
            torch.cuda.synchronize()

            gpu_result, gpu_time = self.elapsed(lambda: ga @ gb)
            torch.cuda.synchronize()

            output, transfer_out = self.elapsed(
                lambda: gpu_result.cpu().numpy()
            )

            result.update({
                "gpu_compute_seconds": gpu_time,
                "gpu_transfer_in_seconds": transfer_in,
                "gpu_transfer_out_seconds": transfer_out,
                "gpu_total_seconds": (
                    transfer_in + gpu_time + transfer_out
                ),
                "results_match": bool(
                    np.allclose(
                        cpu_result, output,
                        rtol=1e-3, atol=1e-3
                    )
                )
            })

        return result

    def run_all(self):
        return {
            "system": self.system_info(),
            "vector": self.vector_test(),
            "matrix": self.matrix_test()
        }


if __name__ == "__main__":
    import json

    lab = GPUComputeLab()

    print("AEGIS CPU-GPU COMPUTE LAB")
    print("=" * 55)

    results = lab.run_all()

    print(json.dumps(
        results,
        indent=4,
        ensure_ascii=False
    ))

    if not results["system"]["gpu_available"]:
        print("\nGPU CUDA not available. CPU tests completed.")
