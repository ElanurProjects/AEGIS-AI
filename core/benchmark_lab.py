
import hashlib
import json
import platform
import statistics
import sys
import time
import traceback

from datetime import datetime
from pathlib import Path


class BenchmarkLab:
    """
    AEGIS AI - Benchmark & Testing Laboratory

    Mevcut bileşenleri değiştirmeden test eder.
    Test ve performans sonuçlarını JSON olarak kaydeder.
    """

    VERSION = "1.0"

    def __init__(self, controller=None, output_dir="reports"):
        self.controller = controller
        self.output_dir = Path(output_dir)
        self.output_dir.mkdir(parents=True, exist_ok=True)

        self.results = []
        self.started_at = None
        self.finished_at = None

    # --------------------------------------------------
    # GENERAL HELPERS
    # --------------------------------------------------

    def _record(self, name, status, details=None, duration_ms=0):
        result = {
            "test": name,
            "status": status,
            "duration_ms": round(duration_ms, 4),
            "details": details or {},
            "timestamp": datetime.now().astimezone().isoformat()
        }

        self.results.append(result)
        return result

    def _run_test(self, name, callback):
        start = time.perf_counter()

        try:
            details = callback()
            elapsed = (time.perf_counter() - start) * 1000

            return self._record(
                name,
                "PASSED",
                details,
                elapsed
            )

        except Exception as exc:
            elapsed = (time.perf_counter() - start) * 1000

            return self._record(
                name,
                "FAILED",
                {
                    "error": str(exc),
                    "exception": type(exc).__name__
                },
                elapsed
            )

    def _get_component(self, name):
        if self.controller is None:
            return None

        return self.controller.get_component(name)

    def _measure(self, callback, iterations=1000):
        callback()

        samples = []

        for _ in range(iterations):
            start = time.perf_counter_ns()
            callback()
            samples.append(time.perf_counter_ns() - start)

        return {
            "iterations": iterations,
            "average_ns": round(statistics.mean(samples), 2),
            "median_ns": round(statistics.median(samples), 2),
            "min_ns": min(samples),
            "max_ns": max(samples),
            "operations_per_second": round(
                1_000_000_000 / statistics.mean(samples),
                2
            )
        }

    # --------------------------------------------------
    # ENVIRONMENT TEST
    # --------------------------------------------------

    def test_environment(self):
        return {
            "python_version": sys.version,
            "platform": platform.platform(),
            "processor": platform.processor(),
            "architecture": platform.machine(),
            "benchmark_version": self.VERSION
        }

    # --------------------------------------------------
    # PYTHON ALU BENCHMARK
    # --------------------------------------------------

    def benchmark_python_alu(self):
        def operation():
            a = 125
            b = 25

            result = (
                (a + b)
                - (a - b)
                + (a * b)
                + (a // b)
                + (a ^ b)
            )

            return result

        measurement = self._measure(
            operation,
            iterations=5000
        )

        measurement["engine"] = "PYTHON"
        measurement["operation"] = "ADD SUB MUL DIV XOR"
        measurement["verification"] = operation() == 3280

        if not measurement["verification"]:
            raise RuntimeError("Python ALU verification failed.")

        return measurement

    # --------------------------------------------------
    # NASM ASSEMBLY TEST AND BENCHMARK
    # --------------------------------------------------

    def benchmark_assembly(self):
        from ai_engine.assembly_bridge import run_assembly_pipeline

        arguments = (1500, 1200, 15, 1)

        first = run_assembly_pipeline(*arguments)

        if not first.get("available"):
            raise RuntimeError("NASM Assembly engine unavailable.")

        if not first.get("executed"):
            raise RuntimeError(
                first.get("error") or "Assembly execution failed."
            )

        if not first.get("verification", {}).get(
            "packed_result_valid", True
        ):
            raise RuntimeError("Assembly packed result verification failed.")

        measurement = self._measure(
            lambda: run_assembly_pipeline(*arguments),
            iterations=200
        )

        measurement.update({
            "engine": first.get("engine"),
            "feature_mask": first.get("feature_mask"),
            "decision": first.get("decision_name"),
            "risk_score": first.get("risk_score"),
            "packed_result": first.get("packed_result"),
            "assembly_executed": first.get("executed"),
            "verification": True
        })

        return measurement

    # --------------------------------------------------
    # CPU LAB TEST
    # --------------------------------------------------

    def test_cpu(self):
        cpu = self._get_component("cpu")

        if cpu is None:
            raise RuntimeError("CPU component unavailable.")

        if not hasattr(cpu, "run_instruction"):
            raise RuntimeError("CPU run_instruction API unavailable.")

        original_registers = None
        original_flags = None

        if isinstance(getattr(cpu, "registers", None), dict):
            original_registers = cpu.registers.copy()

        if isinstance(getattr(cpu, "flags", None), dict):
            original_flags = cpu.flags.copy()

        try:
            result = cpu.run_instruction("ADD RAX 1")

            registers = getattr(cpu, "registers", {})
            return {
                "engine": "AEGIS CPU LAB",
                "instruction": "ADD RAX 1",
                "execution_result": str(result),
                "rax_after_execution": registers.get("RAX"),
                "instruction_executed": True
            }

        finally:
            if original_registers is not None:
                cpu.registers.clear()
                cpu.registers.update(original_registers)

            if original_flags is not None:
                cpu.flags.clear()
                cpu.flags.update(original_flags)

    # --------------------------------------------------
    # MEMORY LAB TEST
    # --------------------------------------------------

    def test_memory(self):
        memory = self._get_component("memory")

        if memory is None:
            raise RuntimeError("Memory component unavailable.")

        if not hasattr(memory, "statistics"):
            raise RuntimeError("Memory statistics API unavailable.")

        stats = memory.statistics()

        if not isinstance(stats, dict):
            raise RuntimeError("Invalid memory statistics response.")

        cache_stats = {}

        if hasattr(memory, "cache_statistics"):
            cache_stats = memory.cache_statistics()

        return {
            "engine": "AEGIS MEMORY LAB",
            "memory_statistics": stats,
            "cache_statistics": cache_stats
        }

    # --------------------------------------------------
    # SECURITY LAB TEST
    # --------------------------------------------------

    def test_security(self):
        security = self._get_component("security")

        if security is None:
            raise RuntimeError("Security component unavailable.")

        if not hasattr(security, "analyze_text"):
            raise RuntimeError("Security text analysis API unavailable.")

        result = security.analyze_text(
            "AEGIS BENCHMARK NORMAL SYSTEM TEST"
        )

        if not isinstance(result, dict):
            raise RuntimeError("Invalid security analysis response.")

        return {
            "engine": "AEGIS SECURITY LAB",
            "analysis_completed": True,
            "risk_score": result.get("risk_score"),
            "severity": result.get("severity"),
            "assembly_executed": result.get(
                "assembly", {}
            ).get("executed", False)
        }

    # --------------------------------------------------
    # OCR ENGINE AVAILABILITY TEST
    # --------------------------------------------------

    def test_ocr(self):
        from ai_engine.ocr_engine import AegisOCREngine

        engine = AegisOCREngine()

        return {
            "engine": "AEGIS OCR ENGINE",
            "initialized": engine is not None,
            "test_type": "ENGINE INITIALIZATION",
            "image_analysis_performed": False,
            "note": "No image was supplied in this test."
        }

    # --------------------------------------------------
    # SHA-256 PERFORMANCE TEST
    # --------------------------------------------------

    def benchmark_sha256(self):
        payload = (
            b"AEGIS AI BENCHMARK SECURITY INTEGRITY TEST "
            * 1024
        )

        expected = hashlib.sha256(payload).hexdigest()

        measurement = self._measure(
            lambda: hashlib.sha256(payload).hexdigest(),
            iterations=1000
        )

        actual = hashlib.sha256(payload).hexdigest()

        if actual != expected:
            raise RuntimeError("SHA-256 verification failed.")

        measurement.update({
            "algorithm": "SHA-256",
            "payload_bytes": len(payload),
            "verification": True
        })

        return measurement

    # --------------------------------------------------
    # COMPLETE TEST SUITE
    # --------------------------------------------------

    def run_all(self):
        self.results = []
        self.started_at = datetime.now().astimezone()

        print("\n" + "=" * 60)
        print(" AEGIS AI | BENCHMARK & TESTING LAB")
        print("=" * 60)

        tests = [
            ("ENVIRONMENT", self.test_environment),
            ("PYTHON ALU BENCHMARK", self.benchmark_python_alu),
            ("NASM ASSEMBLY BENCHMARK", self.benchmark_assembly),
            ("CPU LAB", self.test_cpu),
            ("MEMORY LAB", self.test_memory),
            ("SECURITY LAB", self.test_security),
            ("OCR ENGINE", self.test_ocr),
            ("SHA-256 BENCHMARK", self.benchmark_sha256)
        ]

        for name, callback in tests:
            print(f"\n[TEST] {name}")

            result = self._run_test(name, callback)

            print(
                f"[{result['status']}] "
                f"{result['duration_ms']} ms"
            )

            if result["status"] == "FAILED":
                print(
                    "[ERROR] "
                    + result["details"].get("error", "Unknown error")
                )

        self.finished_at = datetime.now().astimezone()

        passed = sum(
            1 for item in self.results
            if item["status"] == "PASSED"
        )

        failed = sum(
            1 for item in self.results
            if item["status"] == "FAILED"
        )

        total = len(self.results)

        report = {
            "system": "AEGIS AI",
            "module": "BENCHMARK & TESTING",
            "version": self.VERSION,
            "started_at": self.started_at.isoformat(),
            "finished_at": self.finished_at.isoformat(),
            "summary": {
                "total_tests": total,
                "passed": passed,
                "failed": failed,
                "success_rate": round(
                    passed / total * 100, 2
                ) if total else 0,
                "overall_status": (
                    "PASSED" if failed == 0 else "ATTENTION_REQUIRED"
                )
            },
            "results": self.results
        }

        filename = (
            "aegis_benchmark_"
            + self.started_at.strftime("%Y%m%d_%H%M%S")
            + ".json"
        )

        report_path = self.output_dir / filename

        with report_path.open("w", encoding="utf-8") as file:
            json.dump(
                report,
                file,
                indent=4,
                ensure_ascii=False,
                default=str
            )

        print("\n" + "=" * 60)
        print(" BENCHMARK SUMMARY")
        print("=" * 60)
        print(f"TOTAL TESTS : {total}")
        print(f"PASSED      : {passed}")
        print(f"FAILED      : {failed}")
        print(f"SUCCESS RATE: {report['summary']['success_rate']}%")
        print(f"REPORT      : {report_path}")
        print("=" * 60)

        return report


if __name__ == "__main__":
    from core.aegis_controller import controller

    lab = BenchmarkLab(controller=controller)
    lab.run_all()
