
from threading import RLock
from collections import deque
import time


class IODevice:
    """Temel I/O aygıt sınıfı."""

    def __init__(self, name, device_type="GENERIC"):
        self.name = str(name).upper()
        self.device_type = str(device_type).upper()

        self.registers = {}
        self.input_buffer = deque()
        self.output_buffer = deque()

        self.active = True
        self.read_count = 0
        self.write_count = 0

    def read(self, address=0):
        if not self.active:
            raise RuntimeError(
                f"{self.name} cihazı aktif değil."
            )

        self.read_count += 1

        if self.input_buffer:
            return self.input_buffer.popleft()

        return self.registers.get(int(address), 0)

    def write(self, address, value):
        if not self.active:
            raise RuntimeError(
                f"{self.name} cihazı aktif değil."
            )

        address = int(address)
        value = int(value)

        self.registers[address] = value
        self.output_buffer.append(value)
        self.write_count += 1

        return True

    def receive_input(self, value):
        self.input_buffer.append(value)

    def get_output(self):
        if not self.output_buffer:
            return None

        return self.output_buffer.popleft()

    def status(self):
        return {
            "name": self.name,
            "type": self.device_type,
            "active": self.active,
            "input_buffer_size": len(self.input_buffer),
            "output_buffer_size": len(self.output_buffer),
            "read_count": self.read_count,
            "write_count": self.write_count
        }


class IOController:
    """
    AEGIS AI - INPUT / OUTPUT CONTROLLER

    Device Management
    Port Mapping
    Memory-Mapped I/O
    Programmed I/O
    Interrupt-Driven I/O
    DMA Transfer Simulation
    """

    def __init__(
        self,
        bus=None,
        interrupt_controller=None
    ):
        self.bus = bus
        self.interrupt_controller = interrupt_controller

        self.lock = RLock()

        self.devices = {}
        self.port_map = {}

        self.transaction_count = 0
        self.history = []

        self.dma_active = False

    # ================================================
    # DEVICE MANAGEMENT
    # ================================================

    def register_device(
        self,
        device,
        start_port,
        end_port=None
    ):
        if not isinstance(device, IODevice):
            raise TypeError(
                "Cihaz IODevice sınıfından türemeli."
            )

        name = device.name

        if name in self.devices:
            raise ValueError(
                f"Cihaz zaten kayıtlı: {name}"
            )

        start_port = int(start_port)

        if end_port is None:
            end_port = start_port

        end_port = int(end_port)

        if start_port < 0 or end_port < start_port:
            raise ValueError("Geçersiz I/O port aralığı.")

        for port in range(start_port, end_port + 1):
            if port in self.port_map:
                raise ValueError(
                    f"Port başka cihaz tarafından kullanılıyor: {port}"
                )

        self.devices[name] = device

        for port in range(start_port, end_port + 1):
            self.port_map[port] = name

        if self.bus is not None:
            self.bus.register_device(name, device)

        return {
            "registered": True,
            "device": name,
            "start_port": start_port,
            "end_port": end_port
        }

    def unregister_device(self, name):
        name = str(name).upper()

        if name not in self.devices:
            return False

        del self.devices[name]

        ports = [
            port
            for port, device_name in self.port_map.items()
            if device_name == name
        ]

        for port in ports:
            del self.port_map[port]

        if self.bus is not None:
            self.bus.unregister_device(name)

        return True

    # ================================================
    # PORT RESOLUTION
    # ================================================

    def _resolve_device(self, port):
        port = int(port)

        if port not in self.port_map:
            raise ValueError(
                f"Tanımsız I/O portu: {port}"
            )

        name = self.port_map[port]

        return self.devices[name]

    # ================================================
    # INPUT
    # ================================================

    def input(self, port):
        with self.lock:
            port = int(port)
            device = self._resolve_device(port)

            value = device.read(port)

            if self.bus is not None:
                self.bus.transfer(
                    device.name,
                    "CPU",
                    port,
                    "IO_READ",
                    value
                )

            self._record(
                "INPUT",
                device.name,
                port,
                value
            )

            return value

    # ================================================
    # OUTPUT
    # ================================================

    def output(self, port, value):
        with self.lock:
            port = int(port)
            device = self._resolve_device(port)

            if self.bus is not None:
                self.bus.transfer(
                    "CPU",
                    device.name,
                    port,
                    "IO_WRITE",
                    value
                )

            device.write(port, value)

            self._record(
                "OUTPUT",
                device.name,
                port,
                value
            )

            return {
                "success": True,
                "device": device.name,
                "port": port,
                "value": value
            }

    # ================================================
    # INTERRUPT-DRIVEN I/O
    # ================================================

    def interrupt_input(self, port, value):
        device = self._resolve_device(port)

        device.receive_input(value)

        if self.interrupt_controller is not None:
            result = self.interrupt_controller.io_interrupt(
                device.name
            )
        else:
            result = {
                "requested": False,
                "reason": "NO_INTERRUPT_CONTROLLER"
            }

        self._record(
            "INTERRUPT_INPUT",
            device.name,
            port,
            value
        )

        return result

    # ================================================
    # DMA SIMULATION
    # ================================================

    def dma_transfer(
        self,
        memory,
        source_address,
        destination_port,
        size
    ):
        if self.dma_active:
            raise RuntimeError(
                "Başka bir DMA aktarımı devam ediyor."
            )

        source_address = int(source_address)
        destination_port = int(destination_port)
        size = int(size)

        if size <= 0:
            raise ValueError("DMA boyutu pozitif olmalı.")

        device = self._resolve_device(destination_port)

        self.dma_active = True

        transferred = 0

        try:
            for offset in range(size):
                value = memory.read_int(
                    source_address + offset,
                    size=1
                )

                device.write(
                    destination_port,
                    value
                )

                transferred += 1

            self._record(
                "DMA_TRANSFER",
                device.name,
                destination_port,
                {
                    "source_address": source_address,
                    "size": transferred
                }
            )

            return {
                "success": True,
                "source_address": source_address,
                "destination_device": device.name,
                "transferred_bytes": transferred
            }

        finally:
            self.dma_active = False

    # ================================================
    # HISTORY
    # ================================================

    def _record(self, operation, device, port, value):
        self.transaction_count += 1

        self.history.append({
            "id": self.transaction_count,
            "operation": operation,
            "device": device,
            "port": port,
            "value": value,
            "timestamp": time.time()
        })

    def get_history(self):
        return list(self.history)

    # ================================================
    # STATUS
    # ================================================

    def status(self):
        return {
            "unit": "AEGIS I/O CONTROLLER",
            "registered_devices": list(
                self.devices.keys()
            ),
            "port_count": len(self.port_map),
            "transaction_count": self.transaction_count,
            "dma_active": self.dma_active,
            "devices": {
                name: device.status()
                for name, device in self.devices.items()
            }
        }


if __name__ == "__main__":
    bus = None
    interrupts = None

    controller = IOController(
        bus=bus,
        interrupt_controller=interrupts
    )

    keyboard = IODevice(
        "KEYBOARD",
        "INPUT"
    )

    display = IODevice(
        "DISPLAY",
        "OUTPUT"
    )

    controller.register_device(
        keyboard,
        0x60
    )

    controller.register_device(
        display,
        0x3F8
    )

    keyboard.receive_input(65)

    print("KEYBOARD INPUT:")
    print(controller.input(0x60))

    print("\nDISPLAY OUTPUT:")
    print(controller.output(0x3F8, 65))

    print("\nSYSTEM STATUS:")
    print(controller.status())
