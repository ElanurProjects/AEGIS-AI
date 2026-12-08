
from threading import RLock
from datetime import datetime


class AegisSystemIntegration:
    """
    AEGIS AI - CENTRAL SYSTEM INTEGRATION

    CPU Architecture
    CPU Lab
    Memory Lab
    Pipeline Lab
    Digital Logic Lab
    Bus Architecture
    Interrupt Controller
    I/O Controller
    Lab Runtime

    Central Status
    Event Management
    """

    def __init__(self):
        self.lock = RLock()

        self.components = {}
        self.initialization_errors = {}

        self.events = []
        self.initialized = False

        self._initialize_components()

    # ==================================================
    # COMPONENT INITIALIZATION
    # ==================================================

    def _initialize_components(self):
        from core.architecture import CPUArchitecture
        from core.lab_runtime import LabRuntime

        from core.bus_model import BusModel
        from core.interrupt_controller import InterruptController
        from core.io_controller import IOController

        from core.pipeline_lab import PipelineLab
        from core.memory_lab import MemoryLab

        self.components["architecture"] = CPUArchitecture()
        self.components["runtime"] = LabRuntime()

        self.components["bus"] = BusModel()

        self.components["interrupts"] = (
            InterruptController(
                self.components["architecture"]
            )
        )

        self.components["io"] = IOController(
            bus=self.components["bus"],
            interrupt_controller=self.components["interrupts"]
        )

        self.components["pipeline"] = PipelineLab()
        self.components["memory"] = MemoryLab()

        self._register_runtime_labs()

        self.initialized = True

        self._event(
            "SYSTEM_INITIALIZED",
            "SUCCESS"
        )

    # ==================================================
    # RUNTIME REGISTRATION
    # ==================================================

    def _register_runtime_labs(self):
        runtime = self.components["runtime"]

        for name in (
            "architecture",
            "bus",
            "interrupts",
            "io",
            "pipeline",
            "memory"
        ):
            runtime.register(
                name,
                self.components[name]
            )

    # ==================================================
    # COMPONENT ACCESS
    # ==================================================

    def get_component(self, name):
        name = str(name).lower()

        if name not in self.components:
            raise KeyError(
                f"AEGIS bileşeni bulunamadı: {name}"
            )

        return self.components[name]

    # ==================================================
    # MEMORY TRANSFER
    # ==================================================

    def memory_read(self, address, size=8):
        memory = self.components["memory"]
        bus = self.components["bus"]

        value = memory.read_int(
            address,
            size
        )

        bus.transfer(
            "RAM",
            "CPU",
            address,
            "READ",
            value
        )

        self._event(
            "MEMORY_READ",
            "SUCCESS",
            {
                "address": address,
                "value": value
            }
        )

        return value

    def memory_write(self, address, value, size=8):
        memory = self.components["memory"]
        bus = self.components["bus"]

        memory.write_int(
            address,
            value,
            size
        )

        bus.transfer(
            "CPU",
            "RAM",
            address,
            "WRITE",
            value
        )

        self._event(
            "MEMORY_WRITE",
            "SUCCESS",
            {
                "address": address,
                "value": value
            }
        )

        return True

    # ==================================================
    # I/O
    # ==================================================

    def register_io_device(
        self,
        device,
        start_port,
        end_port=None
    ):
        result = self.components["io"].register_device(
            device,
            start_port,
            end_port
        )

        self._event(
            "IO_DEVICE_REGISTERED",
            "SUCCESS",
            result
        )

        return result

    def io_input(self, port):
        return self.components["io"].input(port)

    def io_output(self, port, value):
        return self.components["io"].output(
            port,
            value
        )

    # ==================================================
    # INTERRUPTS
    # ==================================================

    def request_interrupt(
        self,
        vector,
        priority=1,
        source="SYSTEM"
    ):
        result = self.components[
            "interrupts"
        ].request_interrupt(
            vector,
            priority,
            source
        )

        self._event(
            "INTERRUPT_REQUESTED",
            "SUCCESS",
            result
        )

        return result

    def process_interrupt(self):
        result = self.components[
            "interrupts"
        ].handle_next()

        self._event(
            "INTERRUPT_PROCESSED",
            "SUCCESS" if result.get("handled") else "INFO",
            result
        )

        return result

    # ==================================================
    # LAB EXECUTION
    # ==================================================

    def execute_lab(self, name, method=None, *args, **kwargs):
        return self.components["runtime"].execute(
            name,
            method,
            *args,
            **kwargs
        )

    # ==================================================
    # SYSTEM EVENTS
    # ==================================================

    def _event(self, name, status, details=None):
        self.events.append({
            "event": name,
            "status": status,
            "details": details,
            "timestamp": datetime.now().isoformat()
        })

    def get_events(self):
        return list(self.events)

    # ==================================================
    # SYSTEM STATUS
    # ==================================================

    def system_status(self):
        component_status = {}

        for name, component in self.components.items():
            if hasattr(component, "status"):
                try:
                    component_status[name] = component.status()

                except Exception as exc:
                    component_status[name] = {
                        "status": "ERROR",
                        "error": str(exc)
                    }

        return {
            "system": "AEGIS AI",
            "version": "5.0",
            "initialized": self.initialized,
            "component_count": len(self.components),
            "components": component_status,
            "event_count": len(self.events),
            "timestamp": datetime.now().isoformat()
        }

    # ==================================================
    # HEALTH
    # ==================================================

    def health_check(self):
        results = {}

        for name, component in self.components.items():
            try:
                if hasattr(component, "status"):
                    component.status()

                results[name] = "READY"

            except Exception as exc:
                results[name] = {
                    "status": "ERROR",
                    "message": str(exc)
                }

        healthy = all(
            value == "READY"
            for value in results.values()
        )

        return {
            "healthy": healthy,
            "components": results
        }


# ======================================================
# CENTRAL SINGLETON
# ======================================================

system = AegisSystemIntegration()


def get_system():
    return system


def get_system_status():
    return system.system_status()


if __name__ == "__main__":
    import json

    print(
        json.dumps(
            system.system_status(),
            indent=4,
            ensure_ascii=False
        )
    )
