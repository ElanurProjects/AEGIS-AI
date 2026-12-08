
import time
import statistics

from ai_engine.assembly_bridge import run_assembly_pipeline


class PerformanceTester:

    def __init__(self):
        self.results = []

    def benchmark_assembly(self, iterations=10000):

        if iterations < 1:
            raise ValueError("Iterations must be at least 1.")

        inputs = (1600, 1500, 15, 1)

        durations = []

        start_total = time.perf_counter()

        for _ in range(iterations):

            start = time.perf_counter()

            result = run_assembly_pipeline(*inputs)

            durations.append(
                (time.perf_counter() - start) * 1_000_000
            )

        total_time = time.perf_counter() - start_total

        report = {
            "component": "x86-64 Assembly Engine",
            "iterations": iterations,
            "total_time_seconds": round(total_time, 6),
            "average_latency_us": round(
                statistics.mean(durations), 3
            ),
            "minimum_latency_us": round(
                min(durations), 3
            ),
            "maximum_latency_us": round(
                max(durations), 3
            ),
            "throughput_per_second": round(
                iterations / total_time, 2
            ),
            "last_result": result
        }

        self.results.append(report)

        return report

    def get_results(self):
        return list(self.results)

    def clear(self):
        self.results.clear()


