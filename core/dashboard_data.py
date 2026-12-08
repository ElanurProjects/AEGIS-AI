
from __future__ import annotations

import importlib
import platform
import sys
from datetime import datetime
from typing import Any


class DashboardData:
    """AEGIS dashboard için güvenli veri sağlayıcı."""

    def __init__(self, controller=None):
        self.controller = controller
        self.last_update = None
        self._cached_status = {}

        if self.controller is None:
            self.controller = self._load_controller()

    @staticmethod
    def _load_controller():
        try:
            module = importlib.import_module("core.aegis_controller")
            return getattr(module, "controller", None)
        except Exception:
            return None

    @staticmethod
    def _safe_call(obj, method_name, default=None, *args, **kwargs):
        if obj is None:
            return default

        method = getattr(obj, method_name, None)
        if not callable(method):
            return default

        try:
            return method(*args, **kwargs)
        except Exception:
            return default

    @staticmethod
    def _safe_attribute(obj, name, default=None):
        try:
            return getattr(obj, name, default)
        except Exception:
            return default

    def _controller_status(self):
        if self.controller is None:
            return {}

        result = self._safe_call(
            self.controller, "system_status", {}
        )
        return result if isinstance(result, dict) else {}

    def get_system_info(self):
        return {
            "name": "AEGIS AI",
            "version": "4.0",
            "python": sys.version.split()[0],
            "platform": platform.platform(),
            "architecture": platform.machine(),
            "last_update": datetime.now().isoformat(
                timespec="seconds"
            ),
        }

    def get_cpu_data(self):
        cpu = self._safe_attribute(self.controller, "cpu")
        registers = self._safe_attribute(cpu, "registers", {})
        flags = self._safe_attribute(cpu, "flags", {})

        if not isinstance(registers, dict):
            registers = {}
        if not isinstance(flags, dict):
            flags = {}

        return {
            "available": cpu is not None,
            "registers": dict(registers),
            "flags": dict(flags),
            "pc": self._safe_attribute(cpu, "pc", 0),
            "halted": self._safe_attribute(cpu, "halted", False),
            "instruction_count": self._safe_attribute(
                cpu, "instruction_count", 0
            ),
        }

    def get_memory_data(self):
        memory = self._safe_attribute(self.controller, "memory")
        statistics = self._safe_call(memory, "statistics", {})

        if not isinstance(statistics, dict):
            statistics = {}

        return {
            "available": memory is not None,
            "statistics": statistics,
            "ram_size": self._safe_attribute(
                memory, "ram_size", None
            ),
        }

    def get_pipeline_data(self):
        pipeline = self._safe_attribute(self.controller, "pipeline")
        status = self._safe_call(pipeline, "status", {})

        return {
            "available": pipeline is not None,
            "status": status if isinstance(status, dict) else {},
        }

    def get_bus_data(self):
        bus = self._safe_attribute(self.controller, "bus")
        status = self._safe_call(bus, "status", {})

        return {
            "available": bus is not None,
            "status": status if isinstance(status, dict) else {},
        }

    def get_digital_logic_data(self):
        logic = self._safe_attribute(
            self.controller, "digital_logic"
        )
        status = self._safe_call(logic, "status", {})

        return {
            "available": logic is not None,
            "status": status if isinstance(status, dict) else {},
            "components": [
                "MUX",
                "DEMUX",
                "Decoder",
                "Encoder",
                "Priority Encoder",
                "Comparator",
                "Zero Detector",
                "Shift Unit",
                "ALU",
                "Flip-Flop",
                "Register",
                "Counter",
            ],
        }

    def get_security_data(self):
        status = self._controller_status()

        security_keys = (
            "security",
            "soc",
            "threats",
            "alerts",
            "events",
            "monitor",
        )

        result = {}
        for key in security_keys:
            if key in status:
                result[key] = status[key]

        return result

    def get_module_status(self):
        names = [
            "cpu",
            "memory",
            "digital_logic",
            "pipeline",
            "bus",
            "interrupts",
            "io",
        ]

        result = {}
        for name in names:
            component = self._safe_attribute(
                self.controller, name
            )
            result[name] = {
                "available": component is not None,
                "status": "ONLINE" if component is not None else "OFFLINE",
            }

        return result

    def get_dashboard_snapshot(self):
        self.last_update = datetime.now().isoformat(
            timespec="seconds"
        )

        snapshot = {
            "system": self.get_system_info(),
            "controller": self._controller_status(),
            "cpu": self.get_cpu_data(),
            "memory": self.get_memory_data(),
            "pipeline": self.get_pipeline_data(),
            "bus": self.get_bus_data(),
            "digital_logic": self.get_digital_logic_data(),
            "security": self.get_security_data(),
            "modules": self.get_module_status(),
            "last_update": self.last_update,
        }

        self._cached_status = snapshot
        return snapshot

    def get_cached_snapshot(self):
        return dict(self._cached_status)

    def get_kpis(self):
        snapshot = self.get_dashboard_snapshot()
        modules = snapshot["modules"]

        online = sum(
            1 for item in modules.values()
            if item["available"]
        )

        return {
            "modules_online": online,
            "modules_total": len(modules),
            "cpu_available": snapshot["cpu"]["available"],
            "memory_available": snapshot["memory"]["available"],
            "assembly_available": self._assembly_available(),
            "last_update": snapshot["last_update"],
        }

    def _assembly_available(self):
        try:
            module = importlib.import_module(
                "assembly.nasm_engine"
            )
            return hasattr(module, "NASMEngine")
        except Exception:
            return False


dashboard_data = DashboardData()
