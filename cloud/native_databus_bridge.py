import ctypes
from pathlib import Path


class NativeDataBus:
    CONTROL_MASK = 0xFF

    def __init__(self):
        root = Path(__file__).resolve().parents[1]
        native = root / "cloud" / "native"

        bus_path = native / "libaegis_databus_linux.so"
        mux_path = native / "libaegis_mux_linux.so"

        if not bus_path.is_file():
            raise FileNotFoundError(bus_path)
        if not mux_path.is_file():
            raise FileNotFoundError(mux_path)

        self.bus = ctypes.CDLL(str(bus_path))
        self.mux = ctypes.CDLL(str(mux_path))

        self.bus.aegis_bus_pack.argtypes = [
            ctypes.c_uint32, ctypes.c_uint32
        ]
        self.bus.aegis_bus_pack.restype = ctypes.c_uint64

        for name in ("aegis_bus_data", "aegis_bus_control"):
            fn = getattr(self.bus, name)
            fn.argtypes = [ctypes.c_uint64]
            fn.restype = ctypes.c_uint32

        self.bus.aegis_bus_validate_control.argtypes = [ctypes.c_uint64]
        self.bus.aegis_bus_validate_control.restype = ctypes.c_uint32

        self.mux.aegis_mux_select.argtypes = [
            ctypes.POINTER(ctypes.c_uint64),
            ctypes.c_uint64,
            ctypes.c_uint32,
            ctypes.POINTER(ctypes.c_uint32),
        ]
        self.mux.aegis_mux_select.restype = ctypes.c_uint64

    @staticmethod
    def _uint32(value, name):
        if isinstance(value, bool) or not isinstance(value, int):
            raise ValueError(f"{name} must be an integer")
        if not 0 <= value <= 0xFFFFFFFF:
            raise ValueError(f"{name} outside uint32 range")
        return value

    def validate_control(self, control):
        control = self._uint32(control, "control")
        return self.bus.aegis_bus_validate_control(control) == 0

    def pack(self, data, control):
        data = self._uint32(data, "data")
        control = self._uint32(control, "control")
        if not self.validate_control(control):
            raise ValueError("Unsupported control signal bits")
        packed = self.bus.aegis_bus_pack(data, control)
        return {
            "packed": packed,
            "data": self.bus.aegis_bus_data(packed),
            "control": self.bus.aegis_bus_control(packed),
        }

    def unpack(self, packed):
        if isinstance(packed, bool) or not isinstance(packed, int):
            raise ValueError("packed must be an integer")
        if not 0 <= packed <= 0xFFFFFFFFFFFFFFFF:
            raise ValueError("packed outside uint64 range")
        data = self.bus.aegis_bus_data(packed)
        control = self.bus.aegis_bus_control(packed)
        if not self.validate_control(control):
            raise ValueError("Unsupported control signal bits")
        return {"data": data, "control": control}

    def select_bus(self, candidates, selector):
        if not isinstance(candidates, (list, tuple)) or not candidates:
            raise ValueError("candidates must be a non-empty list")
        if len(candidates) > 0xFFFFFFFF:
            raise ValueError("too many candidates")
        if isinstance(selector, bool) or not isinstance(selector, int):
            raise ValueError("selector must be an integer")
        if not 0 <= selector < len(candidates):
            raise ValueError("selector outside candidate range")

        values = []
        for item in candidates:
            if isinstance(item, bool) or not isinstance(item, int):
                raise ValueError("candidate must be an integer")
            if not 0 <= item <= 0xFFFFFFFFFFFFFFFF:
                raise ValueError("candidate outside uint64 range")
            values.append(item)

        array = (ctypes.c_uint64 * len(values))(*values)
        status = ctypes.c_uint32(99)
        selected = self.mux.aegis_mux_select(
            array, len(values), selector, ctypes.byref(status)
        )
        if status.value != 0:
            raise RuntimeError("NASM MUX rejected selection")
        return self.unpack(selected)
