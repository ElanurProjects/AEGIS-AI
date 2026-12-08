
from collections import deque
from threading import RLock
import time


class InterruptController:
    """
    AEGIS AI - INTERRUPT CONTROLLER

    IRQ Management
    Interrupt Priority
    Interrupt Vector Table
    ISR Dispatch
    Context Save / Restore
    Interrupt Enable / Disable
    Timer Interrupt
    """

    def __init__(self, cpu=None):
        self.cpu = cpu
        self.lock = RLock()

        self.enabled = True
        self.pending = deque()
        self.handlers = {}

        self.interrupt_count = 0
        self.handled_count = 0
        self.rejected_count = 0

        self.active_interrupt = None
        self.history = []

        self.vector_table = {
            0: "DIVIDE_ERROR",
            1: "DEBUG",
            2: "NON_MASKABLE",
            3: "BREAKPOINT",
            4: "OVERFLOW",
            8: "DOUBLE_FAULT",
            14: "PAGE_FAULT",
            32: "TIMER",
            33: "KEYBOARD",
            34: "MOUSE",
            35: "NETWORK"
        }

        self.register_default_handlers()

    # ================================================
    # HANDLERS
    # ================================================

    def register_handler(self, vector, name, handler):
        vector = int(vector)

        if not callable(handler):
            raise TypeError("ISR fonksiyonu callable olmalı.")

        self.handlers[vector] = {
            "name": str(name),
            "handler": handler
        }

        return True

    def register_default_handlers(self):
        for vector, name in self.vector_table.items():
            self.register_handler(
                vector,
                name,
                self._default_handler
            )

    @staticmethod
    def _default_handler(interrupt):
        return {
            "handled": True,
            "message": (
                f"Default ISR işlendi: "
                f"{interrupt['name']}"
            )
        }

    # ================================================
    # INTERRUPT CONTROL
    # ================================================

    def enable_interrupts(self):
        self.enabled = True
        return True

    def disable_interrupts(self):
        self.enabled = False
        return True

    # ================================================
    # IRQ REQUEST
    # ================================================

    def request_interrupt(
        self,
        vector,
        priority=1,
        source="UNKNOWN",
        payload=None
    ):
        vector = int(vector)
        priority = int(priority)

        if vector < 0:
            raise ValueError("Interrupt vector negatif olamaz.")

        if priority < 0:
            raise ValueError("Priority negatif olamaz.")

        with self.lock:
            interrupt = {
                "vector": vector,
                "name": self.vector_table.get(
                    vector, "CUSTOM_INTERRUPT"
                ),
                "priority": priority,
                "source": str(source),
                "payload": payload,
                "timestamp": time.time()
            }

            self.pending.append(interrupt)
            self.interrupt_count += 1

            self.history.append({
                "event": "IRQ_REQUEST",
                **interrupt
            })

            return {
                "requested": True,
                "vector": vector,
                "priority": priority
            }

    # ================================================
    # PRIORITY
    # ================================================

    def get_next_interrupt(self):
        if not self.pending:
            return None

        selected = max(
            self.pending,
            key=lambda item: item["priority"]
        )

        self.pending.remove(selected)

        return selected

    # ================================================
    # CPU CONTEXT
    # ================================================

    def save_context(self):
        if self.cpu is None:
            return {}

        registers = getattr(self.cpu, "registers", {})
        flags = getattr(self.cpu, "flags", {})

        return {
            "registers": dict(registers),
            "flags": dict(flags),
            "pc": getattr(self.cpu, "pc", 0)
        }

    def restore_context(self, context):
        if self.cpu is None or not context:
            return False

        if hasattr(self.cpu, "registers"):
            self.cpu.registers.update(
                context.get("registers", {})
            )

        if hasattr(self.cpu, "flags"):
            self.cpu.flags.update(
                context.get("flags", {})
            )

        if hasattr(self.cpu, "pc"):
            self.cpu.pc = context.get(
                "pc", self.cpu.pc
            )

        return True

    # ================================================
    # INTERRUPT DISPATCH
    # ================================================

    def handle_next(self):
        with self.lock:
            if not self.enabled:
                return {
                    "handled": False,
                    "reason": "INTERRUPTS_DISABLED"
                }

            if self.active_interrupt is not None:
                return {
                    "handled": False,
                    "reason": "INTERRUPT_ALREADY_ACTIVE"
                }

            interrupt = self.get_next_interrupt()

            if interrupt is None:
                return {
                    "handled": False,
                    "reason": "NO_PENDING_INTERRUPT"
                }

            vector = interrupt["vector"]

            handler_info = self.handlers.get(vector)

            if handler_info is None:
                self.rejected_count += 1

                self.history.append({
                    "event": "UNKNOWN_INTERRUPT",
                    "vector": vector
                })

                return {
                    "handled": False,
                    "reason": "UNKNOWN_VECTOR",
                    "vector": vector
                }

            context = self.save_context()

            previous_enabled = self.enabled

            self.enabled = False
            self.active_interrupt = interrupt

            try:
                result = handler_info["handler"](
                    interrupt
                )

                self.handled_count += 1

                record = {
                    "event": "ISR_EXECUTED",
                    "vector": vector,
                    "name": handler_info["name"],
                    "source": interrupt["source"],
                    "result": result
                }

                self.history.append(record)

                return {
                    "handled": True,
                    "interrupt": interrupt,
                    "isr": handler_info["name"],
                    "result": result,
                    "context_saved": bool(context)
                }

            except Exception as exc:
                self.history.append({
                    "event": "ISR_ERROR",
                    "vector": vector,
                    "error": str(exc)
                })

                return {
                    "handled": False,
                    "reason": "ISR_ERROR",
                    "error": str(exc)
                }

            finally:
                self.restore_context(context)
                self.active_interrupt = None
                self.enabled = previous_enabled

    # ================================================
    # TIMER
    # ================================================

    def timer_interrupt(self):
        return self.request_interrupt(
            vector=32,
            priority=5,
            source="SYSTEM_TIMER"
        )

    # ================================================
    # I/O INTERRUPTS
    # ================================================

    def io_interrupt(self, device, priority=3):
        device = str(device).upper()

        vectors = {
            "KEYBOARD": 33,
            "MOUSE": 34,
            "NETWORK": 35
        }

        vector = vectors.get(device)

        if vector is None:
            return {
                "requested": False,
                "reason": "UNKNOWN_DEVICE"
            }

        return self.request_interrupt(
            vector=vector,
            priority=priority,
            source=device
        )

    # ================================================
    # STATUS
    # ================================================

    def status(self):
        return {
            "unit": "AEGIS INTERRUPT CONTROLLER",
            "enabled": self.enabled,
            "pending_count": len(self.pending),
            "active_interrupt": self.active_interrupt,
            "interrupt_count": self.interrupt_count,
            "handled_count": self.handled_count,
            "rejected_count": self.rejected_count,
            "registered_vectors": list(
                self.handlers.keys()
            )
        }

    def get_history(self):
        return list(self.history)


if __name__ == "__main__":
    controller = InterruptController()

    controller.timer_interrupt()
    controller.io_interrupt("KEYBOARD")

    print("INTERRUPT RESULT:")
    print(controller.handle_next())

    print("\nSTATUS:")
    print(controller.status())
