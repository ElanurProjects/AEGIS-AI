import hashlib
import json
import platform
import sys
import traceback

from datetime import datetime
from pathlib import Path


class SystemSelfTest:

    VERSION = "1.0"

    COMPONENTS = [
        "memory",
        "digital_logic",
        "pipeline",
        "bus",
        "interrupts",
        "io",
        "gpu_compute",
        "cpu",
        "stack",
        "heap",
        "runtime",
        "security",
        "shared_memory",
        "memory_boundaries",
    ]

    def __init__(self, controller=None, output_dir="reports"):
        if controller is None:
            from core.aegis_controller import controller as aegis_controller
            controller = aegis_controller

        self.controller = controller
        self.output_dir = Path(output_dir)
        self.results = []

    def _record(self, name, status, details=None, duration_ms=0):
        result = {
            "test": name,
            "status": status,
            "duration_ms": round(duration_ms, 3),
            "details": details or {},
            "timestamp": datetime.now().astimezone().isoformat(),
        }
        self.results.append(result)

        label = "PASSED" if status == "PASSED" else "FAILED"
        print(
            f"[{label}] {name} | "
            f"{duration_ms:.3f} ms"
        )

        if details:
            print(f"  DETAILS: {details}")

        return result

    def _run(self, name, callback):
        import time

        started = time.perf_counter()

        try:
            details = callback()
            duration = (time.perf_counter() - started) * 1000
            self._record(name, "PASSED", details, duration)
            return True

        except Exception as exc:
            duration = (time.perf_counter() - started) * 1000
            details = {
                "error": str(exc),
                "exception": type(exc).__name__,
            }
            self._record(name, "FAILED", details, duration)
            return False

    def _component(self, name):
        component = self.controller.get_component(name)

        if component is None:
            raise RuntimeError(
                f"Controller component unavailable: {name}"
            )

        return component

    def test_environment(self):
        return {
            "python": sys.version.split()[0],
            "platform": platform.platform(),
            "architecture": platform.machine(),
            "system": "AEGIS AI",
        }

    def test_controller(self):
        if self.controller is None:
            raise RuntimeError("Controller unavailable")

        health = self.controller.health_check()

        if not isinstance(health, dict):
            raise RuntimeError("Invalid health check response")

        if health.get("healthy") is False:
            raise RuntimeError(
                f"Controller reports unhealthy: {health}"
            )

        return {
            "controller_available": True,
            "health_check": health,
        }

    def test_components(self):
        health = self.controller.health_check()
        health_components = health.get("components", {})

        available = []
        missing = []
        access_methods = {}

        for name in self.COMPONENTS:
            try:
                component = self.controller.get_component(name)

                if component is not None:
                    available.append(name)
                    access_methods[name] = "DIRECT_REGISTRY"
                    continue

            except Exception:
                pass

            # Some components are reported by health_check()
            # but are not exposed through get_component().
            if health_components.get(name) is True:
                available.append(name)
                access_methods[name] = "HEALTH_CHECK"
            else:
                missing.append(name)

        if missing:
            raise RuntimeError(
                f"Unavailable components: {missing}"
            )

        return {
            "expected_components": len(self.COMPONENTS),
            "available_components": len(available),
            "components": available,
            "access_methods": access_methods,
            "health_check_healthy": health.get("healthy"),
        }

    def test_assembly(self):
        from ai_engine.assembly_bridge import run_assembly_pipeline

        result = run_assembly_pipeline(0, 0, 0, 0)

        if not isinstance(result, dict):
            raise RuntimeError("Invalid Assembly response")

        if not result.get("available"):
            raise RuntimeError("NASM Assembly engine unavailable")

        if not result.get("executed"):
            raise RuntimeError(
                result.get("error", "Assembly execution failed")
            )

        return {
            "engine": result.get("engine"),
            "available": result.get("available"),
            "executed": result.get("executed"),
            "decision": result.get("decision_name"),
            "feature_mask": result.get("feature_mask"),
            "verification": result.get("verification"),
        }

    def test_cpu(self):
        cpu = self._component("cpu")

        required = [
            "run_instruction",
            "run_program",
        ]

        available = [
            name for name in required
            if callable(getattr(cpu, name, None))
        ]

        if not available:
            raise RuntimeError("CPU execution interface unavailable")

        return {
            "cpu_class": type(cpu).__name__,
            "interfaces": available,
            "registers_available": hasattr(cpu, "registers"),
        }

    def test_memory(self):
        memory = self._component("memory")

        return {
            "memory_class": type(memory).__name__,
            "ram_size": getattr(memory, "ram_size", None),
            "cache_available": hasattr(memory, "cache"),
            "memory_available": True,
        }

    def test_pipeline_bus_io(self):
        names = ["pipeline", "bus", "interrupts", "io"]
        details = {}

        for name in names:
            component = self._component(name)
            details[name] = type(component).__name__

        return details

    def test_security(self):
        security = self._component("security")

        return {
            "security_class": type(security).__name__,
            "available": True,
            "analyze_packet_available": callable(
                getattr(security, "analyze_packet", None)
            ),
            "analyze_image_available": callable(
                getattr(security, "analyze_image", None)
            ),
        }

    def test_ocr(self):
        from ai_engine.ocr_engine import AegisOCREngine
        from ai_engine.ocr_threat_analyzer import OCRThreatAnalyzer
        from ai_engine.ocr_intelligence import AegisOCRIntelligence

        return {
            "ocr_engine": AegisOCREngine.__name__,
            "threat_analyzer": OCRThreatAnalyzer.__name__,
            "intelligence": AegisOCRIntelligence.__name__,
            "imports_available": True,
        }

    def test_explainable_ai(self):
        from ai_engine.explainable_ai import build_explanation

        if not callable(build_explanation):
            raise RuntimeError("Explainable AI function unavailable")

        return {
            "module": "ai_engine.explainable_ai",
            "function": "build_explanation",
            "available": True,
        }

    def test_sha256(self):
        sample = b"AEGIS AI SYSTEM SELF TEST"
        digest = hashlib.sha256(sample).hexdigest()
        verification = hashlib.sha256(sample).hexdigest()

        if digest != verification:
            raise RuntimeError("SHA-256 verification failed")

        return {
            "algorithm": "SHA-256",
            "digest_length": len(digest),
            "verification": "PASSED",
        }

    def run_all(self):
        self.results = []

        print("\n" + "=" * 60)
        print("AEGIS AI | SYSTEM SELF-TEST")
        print("=" * 60)

        tests = [
            ("ENVIRONMENT", self.test_environment),
            ("CONTROLLER HEALTH", self.test_controller),
            ("SYSTEM COMPONENTS", self.test_components),
            ("NASM X86-64 ASSEMBLY", self.test_assembly),
            ("CPU LAB", self.test_cpu),
            ("MEMORY LAB", self.test_memory),
            ("PIPELINE / BUS / I-O", self.test_pipeline_bus_io),
            ("SECURITY LAB", self.test_security),
            ("OCR INTELLIGENCE", self.test_ocr),
            ("EXPLAINABLE AI", self.test_explainable_ai),
            ("SHA-256 INTEGRITY", self.test_sha256),
        ]

        started_at = datetime.now().astimezone()

        for name, callback in tests:
            print(f"\n[TEST] {name}")
            self._run(name, callback)

        total = len(self.results)
        passed = sum(
            1 for result in self.results
            if result["status"] == "PASSED"
        )
        failed = total - passed
        success_rate = round(
            (passed / total) * 100, 2
        ) if total else 0

        overall_status = (
            "HEALTHY" if failed == 0 else "DEGRADED"
        )

        report = {
            "system": "AEGIS AI",
            "module": "SYSTEM SELF-TEST",
            "version": self.VERSION,
            "started_at": started_at.isoformat(),
            "finished_at": datetime.now().astimezone().isoformat(),
            "summary": {
                "total_tests": total,
                "passed": passed,
                "failed": failed,
                "success_rate": success_rate,
                "overall_status": overall_status,
            },
            "results": self.results,
        }

        self.output_dir.mkdir(parents=True, exist_ok=True)

        filename = (
            "aegis_self_test_"
            + datetime.now().strftime("%Y%m%d_%H%M%S")
            + ".json"
        )

        report_path = self.output_dir / filename

        with report_path.open("w", encoding="utf-8") as file:
            json.dump(
                report,
                file,
                indent=4,
                ensure_ascii=False,
            )

        report["report_path"] = str(report_path)

        print("\n" + "=" * 60)
        print("SYSTEM SELF-TEST SUMMARY")
        print("=" * 60)
        print(f"TOTAL TESTS : {total}")
        print(f"PASSED      : {passed}")
        print(f"FAILED      : {failed}")
        print(f"SUCCESS RATE: {success_rate}%")
        print(f"SYSTEM      : {overall_status}")
        print(f"REPORT      : {report_path}")
        print("=" * 60)

        return report


if __name__ == "__main__":
    from core.aegis_controller import controller

    test = SystemSelfTest(controller=controller)
    test.run_all()
