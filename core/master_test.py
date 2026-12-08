
from __future__ import annotations

import importlib
import json
import platform
import sys
import traceback
from datetime import datetime
from pathlib import Path
from typing import Any


BASE_DIR = Path(__file__).resolve().parent.parent
REPORT_DIR = BASE_DIR / "reports"
REPORT_FILE = REPORT_DIR / "master_test_report.json"


class MasterTest:
    """AEGIS AI merkezi modül ve entegrasyon test yöneticisi."""

    def __init__(self):
        self.results: list[dict[str, Any]] = []
        self.started_at = datetime.now().isoformat(timespec="seconds")

    def record(self, name: str, success: bool, message: str = "",
               details: Any = None):
        self.results.append({
            "name": name,
            "success": bool(success),
            "message": str(message),
            "details": details,
            "timestamp": datetime.now().isoformat(timespec="seconds"),
        })

    def test_import(self, module_name: str):
        try:
            module = importlib.import_module(module_name)
            self.record(
                f"IMPORT: {module_name}",
                True,
                "Modül başarıyla yüklendi."
            )
            return module
        except Exception as exc:
            self.record(
                f"IMPORT: {module_name}",
                False,
                f"{type(exc).__name__}: {exc}"
            )
            return None

    def test_file_structure(self):
        required = [
            "main.py",
            "core",
            "interface",
            "assembly",
            "ai_engine",
        ]

        for item in required:
            path = BASE_DIR / item
            self.record(
                f"FILE: {item}",
                path.exists(),
                "Bulundu." if path.exists() else "Eksik."
            )

    def test_assembly(self):
        module = self.test_import("assembly.nasm_engine")
        if module is None:
            return

        try:
            engine_class = getattr(module, "NASMEngine", None)
            if engine_class is None:
                self.record("ASSEMBLY ENGINE", False,
                            "NASMEngine sınıfı bulunamadı.")
                return

            engine = engine_class()
            self.record("ASSEMBLY INITIALIZATION", True,
                        "NASMEngine oluşturuldu.")

            self_test = getattr(engine, "self_test", None)
            if not callable(self_test):
                self.record("ASSEMBLY SELF TEST", False,
                            "self_test metodu bulunamadı.")
                return

            result = self_test()
            success = bool(result.get("success", False)) if isinstance(
                result, dict
            ) else bool(result)

            self.record(
                "ASSEMBLY SELF TEST",
                success,
                "Assembly test sonucu alındı.",
                result
            )
        except Exception as exc:
            self.record("ASSEMBLY", False,
                        f"{type(exc).__name__}: {exc}")

    def test_digital_logic(self):
        module = self.test_import("core.digital_logic_lab")
        if module is None:
            return

        try:
            lab_class = getattr(module, "DigitalLogicLab", None)
            if lab_class is None:
                raise AttributeError("DigitalLogicLab sınıfı bulunamadı.")

            lab = lab_class(width=8)
            tests = [
                ("MUX", lambda: lab.mux([0, 1], 1)),
                ("DEMUX", lambda: lab.demux(1, 0, 2)),
                ("DECODER", lambda: lab.decoder(2, 1)),
                ("ENCODER", lambda: lab.encoder([0, 1, 0, 0])),
                ("ZERO DETECTOR", lambda: lab.zero_detector(0)),
                ("SHIFT LEFT", lambda: lab.shift_left(1, 1)),
                ("SHIFT RIGHT", lambda: lab.shift_right(2, 1)),
            ]

            for name, action in tests:
                try:
                    value = action()
                    self.record(
                        f"DIGITAL LOGIC: {name}",
                        True,
                        "İşlem tamamlandı.",
                        value
                    )
                except Exception as exc:
                    self.record(
                        f"DIGITAL LOGIC: {name}",
                        False,
                        f"{type(exc).__name__}: {exc}"
                    )
        except Exception as exc:
            self.record("DIGITAL LOGIC", False,
                        f"{type(exc).__name__}: {exc}")

    def test_module_imports(self):
        modules = [
            "core.cpu_lab",
            "core.memory_lab",
            "core.memory_model",
            "core.pipeline_lab",
            "core.bus_model",
            "core.control_unit",
            "core.stack_lab",
            "core.aegis_controller",
            "core.dashboard_data",
        ]

        for name in modules:
            self.test_import(name)

    def test_controller(self):
        module = self.test_import("core.aegis_controller")
        if module is None:
            return

        controller = getattr(module, "controller", None)
        if controller is None:
            self.record("CONTROLLER", False,
                        "controller nesnesi bulunamadı.")
            return

        self.record("CONTROLLER", True,
                    "Merkezi controller yüklendi.")

        status_method = getattr(controller, "system_status", None)
        if callable(status_method):
            try:
                result = status_method()
                self.record("CONTROLLER STATUS", True,
                            "Sistem durumu alındı.", result)
            except Exception as exc:
                self.record("CONTROLLER STATUS", False,
                            str(exc))

    def test_gui_import(self):
        try:
            from PySide6.QtWidgets import QApplication
            self.record("PYSide6", True, "PySide6 kullanılabilir.")
        except Exception as exc:
            self.record("PYSIDE6", False, str(exc))
            return

        self.test_import("interface.dashboard")

    def summary(self):
        total = len(self.results)
        passed = sum(1 for item in self.results if item["success"])
        failed = total - passed

        return {
            "project": "AEGIS AI",
            "version": "4.0",
            "started_at": self.started_at,
            "finished_at": datetime.now().isoformat(timespec="seconds"),
            "environment": {
                "python": sys.version,
                "platform": platform.platform(),
                "architecture": platform.machine(),
            },
            "summary": {
                "total": total,
                "passed": passed,
                "failed": failed,
                "success_rate": round(
                    passed / total * 100, 2
                ) if total else 0,
            },
            "tests": self.results,
        }

    def save_report(self):
        REPORT_DIR.mkdir(parents=True, exist_ok=True)
        report = self.summary()
        REPORT_FILE.write_text(
            json.dumps(report, indent=4, ensure_ascii=False, default=str),
            encoding="utf-8"
        )
        return report

    def run_all(self):
        print("\n" + "=" * 60)
        print("AEGIS AI | MASTER SYSTEM TEST")
        print("=" * 60)

        self.test_file_structure()
        self.test_assembly()
        self.test_digital_logic()
        self.test_module_imports()
        self.test_controller()
        self.test_gui_import()

        report = self.save_report()
        summary = report["summary"]

        print("\n" + "=" * 60)
        print("TEST SONUÇLARI")
        print("=" * 60)
        print(f"Toplam : {summary['total']}")
        print(f"Başarılı: {summary['passed']}")
        print(f"Başarısız: {summary['failed']}")
        print(f"Başarı oranı: %{summary['success_rate']}")
        print(f"\nRapor: {REPORT_FILE}")

        for item in self.results:
            status = "PASS" if item["success"] else "FAIL"
            print(f"[{status}] {item['name']} - {item['message']}")

        return report


def run_master_test():
    return MasterTest().run_all()


if __name__ == "__main__":
    run_master_test()
