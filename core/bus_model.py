
from threading import RLock
from collections import deque


class BusTransaction:
    def __init__(
        self,
        source,
        destination,
        address,
        operation,
        data=None,
        width=64
    ):
        self.source = source
        self.destination = destination
        self.address = int(address)
        self.operation = str(operation).upper()
        self.data = data
        self.width = int(width)

    def to_dict(self):
        return {
            "source": self.source,
            "destination": self.destination,
            "address": self.address,
            "operation": self.operation,
            "data": self.data,
            "width": self.width
        }


class BusModel:
    """
    AEGIS AI - SYSTEM BUS ARCHITECTURE

    Data Bus
    Address Bus
    Control Bus
    Bus Arbitration
    Memory Transfer
    I/O Transfer
    Transaction History
    """

    def __init__(
        self,
        data_width=64,
        address_width=64,
        control_width=8
    ):
        self.data_width = int(data_width)
        self.address_width = int(address_width)
        self.control_width = int(control_width)

        if min(
            self.data_width,
            self.address_width,
            self.control_width
        ) <= 0:
            raise ValueError("Bus genişlikleri pozitif olmalı.")

        self.data_bus = 0
        self.address_bus = 0
        self.control_bus = 0

        self.lock = RLock()

        self.transaction_count = 0
        self.read_count = 0
        self.write_count = 0
        self.io_count = 0

        self.history = []
        self.pending_requests = deque()
        self.active_master = None

        self.devices = {}

    # ==================================================
    # DEVICE REGISTRATION
    # ==================================================

    def register_device(self, name, device):
        name = str(name).upper()

        if name in self.devices:
            raise ValueError(
                f"Cihaz zaten kayıtlı: {name}"
            )

        self.devices[name] = device

        return {
            "registered": True,
            "device": name
        }

    def unregister_device(self, name):
        name = str(name).upper()

        if name not in self.devices:
            return False

        del self.devices[name]
        return True

    # ==================================================
    # BUS WIDTH
    # ==================================================

    @staticmethod
    def _mask(width):
        return (1 << width) - 1

    def _validate_address(self, address):
        address = int(address)

        if address < 0:
            raise ValueError("Negatif adres kullanılamaz.")

        if address > self._mask(self.address_width):
            raise ValueError("Adres bus sınırını aşıyor.")

        return address

    def _validate_data(self, data):
        data = int(data)

        if data < 0:
            raise ValueError("Negatif bus verisi kullanılamaz.")

        if data > self._mask(self.data_width):
            raise ValueError("Veri bus genişliğini aşıyor.")

        return data

    # ==================================================
    # ADDRESS BUS
    # ==================================================

    def set_address(self, address):
        with self.lock:
            self.address_bus = self._validate_address(address)
            return self.address_bus

    # ==================================================
    # DATA BUS
    # ==================================================

    def set_data(self, data):
        with self.lock:
            self.data_bus = self._validate_data(data)
            return self.data_bus

    # ==================================================
    # CONTROL BUS
    # ==================================================

    @staticmethod
    def _control_signals():
        return {
            "IDLE": 0,
            "READ": 1,
            "WRITE": 2,
            "IO_READ": 3,
            "IO_WRITE": 4,
            "INTERRUPT": 5,
            "ACK": 6
        }

    def set_control(self, operation):
        operation = str(operation).upper()

        signals = self._control_signals()

        if operation not in signals:
            raise ValueError(
                f"Geçersiz kontrol sinyali: {operation}"
            )

        self.control_bus = signals[operation]

        return {
            "operation": operation,
            "control_code": self.control_bus
        }

    # ==================================================
    # BUS ARBITRATION
    # ==================================================

    def request_bus(self, master, priority=1):
        request = {
            "master": str(master).upper(),
            "priority": int(priority)
        }

        self.pending_requests.append(request)

        return {
            "requested": True,
            "request": request
        }

    def arbitrate(self):
        if not self.pending_requests:
            self.active_master = None
            return None

        requests = list(self.pending_requests)

        selected = max(
            requests,
            key=lambda item: item["priority"]
        )

        self.pending_requests.remove(selected)
        self.active_master = selected["master"]

        return {
            "granted": True,
            "master": self.active_master,
            "priority": selected["priority"]
        }

    def release_bus(self, master):
        master = str(master).upper()

        if self.active_master != master:
            return False

        self.active_master = None
        return True

    # ==================================================
    # TRANSACTION
    # ==================================================

    def transfer(
        self,
        source,
        destination,
        address,
        operation,
        data=None
    ):
        operation = str(operation).upper()

        if operation not in (
            "READ", "WRITE", "IO_READ", "IO_WRITE"
        ):
            raise ValueError(
                "Desteklenmeyen transfer işlemi."
            )

        with self.lock:
            address = self._validate_address(address)

            if operation in ("WRITE", "IO_WRITE"):
                data = self._validate_data(data)

            self.set_address(address)
            self.set_control(operation)

            if data is not None:
                self.set_data(data)

            transaction = BusTransaction(
                source=source,
                destination=destination,
                address=address,
                operation=operation,
                data=data,
                width=self.data_width
            )

            self.transaction_count += 1

            if operation in ("READ", "IO_READ"):
                self.read_count += 1

            if operation in ("WRITE", "IO_WRITE"):
                self.write_count += 1

            if operation in ("IO_READ", "IO_WRITE"):
                self.io_count += 1

            record = transaction.to_dict()
            record["transaction_id"] = self.transaction_count

            self.history.append(record)

            return record

    # ==================================================
    # MEMORY ACCESS
    # ==================================================

    def memory_read(self, address, memory):
        self.transfer(
            "CPU",
            "RAM",
            address,
            "READ"
        )

        value = memory.read_int(address)
        self.set_data(value)

        return value

    def memory_write(self, address, value, memory):
        self.transfer(
            "CPU",
            "RAM",
            address,
            "WRITE",
            value
        )

        memory.write_int(address, value)

        return {
            "success": True,
            "address": address,
            "value": value
        }

    # ==================================================
    # I/O
    # ==================================================

    def io_write(self, device_name, address, value):
        device_name = str(device_name).upper()

        if device_name not in self.devices:
            raise ValueError(
                f"I/O cihazı bulunamadı: {device_name}"
            )

        self.transfer(
            "CPU",
            device_name,
            address,
            "IO_WRITE",
            value
        )

        device = self.devices[device_name]

        if hasattr(device, "write"):
            device.write(address, value)
        else:
            raise TypeError(
                f"{device_name} cihazında write metodu yok."
            )

        return {
            "success": True,
            "device": device_name,
            "address": address,
            "value": value
        }

    def io_read(self, device_name, address):
        device_name = str(device_name).upper()

        if device_name not in self.devices:
            raise ValueError(
                f"I/O cihazı bulunamadı: {device_name}"
            )

        device = self.devices[device_name]

        if not hasattr(device, "read"):
            raise TypeError(
                f"{device_name} cihazında read metodu yok."
            )

        value = device.read(address)

        self.transfer(
            device_name,
            "CPU",
            address,
            "IO_READ",
            value
        )

        return value

    # ==================================================
    # STATUS
    # ==================================================

    def status(self):
        return {
            "unit": "AEGIS SYSTEM BUS",
            "status": "READY",
            "data_bus_width": self.data_width,
            "address_bus_width": self.address_width,
            "control_bus_width": self.control_width,
            "data_bus": self.data_bus,
            "address_bus": self.address_bus,
            "control_bus": self.control_bus,
            "active_master": self.active_master,
            "registered_devices": list(self.devices.keys()),
            "transaction_count": self.transaction_count,
            "read_count": self.read_count,
            "write_count": self.write_count,
            "io_count": self.io_count,
            "pending_requests": len(self.pending_requests)
        }

    def get_history(self):
        with self.lock:
            return list(self.history)

    def get_status(self):
        return self.status()

    def reset_statistics(self):
        with self.lock:
            self.transaction_count = 0
            self.read_count = 0
            self.write_count = 0
            self.io_count = 0
            self.history.clear()

    def reset(self):
        with self.lock:
            self.data_bus = 0
            self.address_bus = 0
            self.control_bus = 0

            self.transaction_count = 0
            self.read_count = 0
            self.write_count = 0
            self.io_count = 0

            self.history.clear()
            self.pending_requests.clear()
            self.active_master = None


# ======================================================
# SYSTEM BUS COMPATIBILITY LAYER
# ======================================================

class SystemBus(BusModel):
    """
    AEGIS SYSTEM BUS

    SystemMonitor ile uyumlu genişletilmiş veri yolu.

    Address Transfer
    Data Transfer
    Control Signals
    Transaction Monitoring
    """

    def __init__(
        self,
        data_width=64,
        address_width=64,
        control_width=8
    ):
        super().__init__(
            data_width=data_width,
            address_width=address_width,
            control_width=control_width
        )

        self.control_signals = {
            "REGISTER_LOAD": 1,
            "ALU_ENABLE": 2,
            "CONTROL_DECISION": 3,
            "MEM_WRITE": 4,
            "MEM_READ": 5,
            "INTERRUPT": 6,
            "HALT": 7
        }

        self.signal_history = []

    # --------------------------------------------------
    # ADDRESS TRANSFER
    # --------------------------------------------------

    def transfer_address(self, address):
        with self.lock:
            return self.set_address(address)

    # --------------------------------------------------
    # DATA TRANSFER
    # --------------------------------------------------

    def transfer_data(self, source, destination, data):
        with self.lock:
            data = self._validate_data(data)
            self.set_data(data)

            self.transaction_count += 1

            record = {
                "transaction_id": self.transaction_count,
                "source": str(source).upper(),
                "destination": str(destination).upper(),
                "address": self.address_bus,
                "operation": "DATA_TRANSFER",
                "data": data,
                "width": self.data_width
            }

            self.history.append(record)

            return record

    # --------------------------------------------------
    # CONTROL SIGNAL
    # --------------------------------------------------

    def send_control_signal(self, signal):
        signal = str(signal).upper()

        with self.lock:
            if signal not in self.control_signals:
                raise ValueError(
                    f"Tanımsız sistem kontrol sinyali: {signal}"
                )

            code = self.control_signals[signal]

            if code > self._mask(self.control_width):
                raise ValueError(
                    "Kontrol sinyali mevcut bus genişliğine sığmıyor."
                )

            self.control_bus = code

            record = {
                "signal": signal,
                "code": code,
                "timestamp": len(self.signal_history) + 1
            }

            self.signal_history.append(record)

            return record

    # --------------------------------------------------
    # STATUS
    # --------------------------------------------------

    def get_status(self):
        result = self.status()

        result["unit"] = "AEGIS SYSTEM BUS"
        result["signal_history_count"] = len(
            self.signal_history
        )

        return result

    # --------------------------------------------------
    # RESET
    # --------------------------------------------------

    def reset(self):
        super().reset()

        with self.lock:
            self.signal_history.clear()


if __name__ == "__main__":
    import json

    class TestMemory:
        def __init__(self):
            self.data = {}

        def read_int(self, address):
            return self.data.get(address, 0)

        def write_int(self, address, value):
            self.data[address] = value

    bus = BusModel(
        data_width=64,
        address_width=64
    )

    memory = TestMemory()

    bus.memory_write(100, 1250, memory)
    result = bus.memory_read(100, memory)

    bus.request_bus("CPU", priority=10)
    arbitration = bus.arbitrate()

    system_bus = SystemBus()

    system_bus.transfer_address(100)
    system_bus.transfer_data("MEMORY", "RAX", 1250)
    system_bus.send_control_signal("ALU_ENABLE")

    print(json.dumps({
        "read_result": result,
        "arbitration": arbitration,
        "bus_status": bus.status(),
        "system_bus_status": system_bus.get_status(),
        "system_bus_history": system_bus.get_history()
    }, indent=4, ensure_ascii=False))
