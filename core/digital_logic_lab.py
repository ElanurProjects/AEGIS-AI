
from threading import RLock


class DigitalLogicLab:
    """
    AEGIS AI - DIGITAL LOGIC LAB

    Combinational:
      MUX, DEMUX, Decoder, Encoder, Comparator
      Zero Detector, Shift, Adders, ALU

    Sequential:
      D Flip-Flop, JK Flip-Flop, Register, Counter
    """

    def __init__(self, width=8):
        self.width = int(width)
        if self.width <= 0:
            raise ValueError("Bit genişliği pozitif olmalı.")

        self.mask = (1 << self.width) - 1
        self.lock = RLock()
        self.history = []
        self.registers = {}
        self.flip_flops = {}

    def _record(self, operation, inputs, output):
        self.history.append({
            "operation": operation,
            "inputs": inputs,
            "output": output
        })
        return output

    def _bits(self, value, width=None):
        width = width or self.width
        return [
            (int(value) >> i) & 1
            for i in reversed(range(width))
        ]

    # ==================================================
    # MUX
    # ==================================================

    def mux(self, inputs, select):
        if not inputs:
            raise ValueError("MUX girişleri boş olamaz.")

        select = int(select)

        if not 0 <= select < len(inputs):
            raise ValueError("MUX seçim değeri geçersiz.")

        return self._record(
            "MUX",
            {"inputs": list(inputs), "select": select},
            inputs[select]
        )

    def mux_2_to_1(self, a, b, select):
        return self.mux([a, b], select)

    def mux_4_to_1(self, inputs, select):
        if len(inputs) != 4:
            raise ValueError("4:1 MUX dört giriş ister.")
        return self.mux(inputs, select)

    def mux_8_to_1(self, inputs, select):
        if len(inputs) != 8:
            raise ValueError("8:1 MUX sekiz giriş ister.")
        return self.mux(inputs, select)

    # ==================================================
    # DEMUX
    # ==================================================

    def demux(self, value, select, output_count):
        output_count = int(output_count)
        select = int(select)

        if output_count <= 0 or not 0 <= select < output_count:
            raise ValueError("Geçersiz DEMUX seçimi.")

        outputs = [0] * output_count
        outputs[select] = value

        return self._record(
            "DEMUX",
            {"value": value, "select": select},
            outputs
        )

    def demux_1_to_2(self, value, select):
        return self.demux(value, select, 2)

    def demux_1_to_4(self, value, select):
        return self.demux(value, select, 4)

    def demux_1_to_8(self, value, select):
        return self.demux(value, select, 8)

    # ==================================================
    # DECODER
    # ==================================================

    def decoder(self, value, input_bits):
        input_bits = int(input_bits)
        value = int(value)

        if input_bits <= 0 or not 0 <= value < (1 << input_bits):
            raise ValueError("Decoder girişi geçersiz.")

        outputs = [0] * (1 << input_bits)
        outputs[value] = 1

        return self._record(
            "DECODER",
            {"value": value, "input_bits": input_bits},
            outputs
        )

    def decoder_2_to_4(self, value):
        return self.decoder(value, 2)

    def decoder_3_to_8(self, value):
        return self.decoder(value, 3)

    def decoder_4_to_16(self, value):
        return self.decoder(value, 4)

    # ==================================================
    # ENCODER
    # ==================================================

    def encoder(self, inputs):
        if not inputs:
            raise ValueError("Encoder girişleri boş olamaz.")

        active = [
            i for i, bit in enumerate(inputs)
            if bit
        ]

        if len(active) != 1:
            raise ValueError(
                "Normal encoder tam olarak bir aktif giriş ister."
            )

        result = active[0]

        return self._record(
            "ENCODER",
            {"inputs": list(inputs)},
            result
        )

    def priority_encoder(self, inputs):
        if not inputs:
            raise ValueError("Giriş listesi boş olamaz.")

        active = [
            i for i, bit in enumerate(inputs)
            if bit
        ]

        if not active:
            return {
                "valid": False,
                "encoded": None
            }

        result = max(active)

        return self._record(
            "PRIORITY_ENCODER",
            {"inputs": list(inputs)},
            {
                "valid": True,
                "encoded": result,
                "binary": format(
                    result,
                    f"0{max(1, (len(inputs)-1).bit_length())}b"
                )
            }
        )

    def encoder_4_to_2(self, inputs):
        if len(inputs) != 4:
            raise ValueError("4:2 encoder dört giriş ister.")
        return self.encoder(inputs)

    def encoder_8_to_3(self, inputs):
        if len(inputs) != 8:
            raise ValueError("8:3 encoder sekiz giriş ister.")
        return self.encoder(inputs)

    # ==================================================
    # COMPARATOR / ZERO DETECTOR
    # ==================================================

    def comparator(self, a, b, signed=False):
        a = int(a) & self.mask
        b = int(b) & self.mask

        if signed:
            sign = 1 << (self.width - 1)
            a = (a ^ sign) - sign
            b = (b ^ sign) - sign

        result = {
            "equal": a == b,
            "not_equal": a != b,
            "greater": a > b,
            "less": a < b
        }

        return self._record(
            "COMPARATOR",
            {"a": a, "b": b, "signed": signed},
            result
        )

    def zero_detector(self, value):
        value = int(value) & self.mask

        return self._record(
            "ZERO_DETECTOR",
            {"value": value},
            {
                "zero": value == 0,
                "nonzero": value != 0,
                "zero_flag": int(value == 0)
            }
        )

    # ==================================================
    # SHIFT
    # ==================================================

    def shift_left(self, value, amount=1):
        value = int(value) & self.mask
        amount = int(amount)

        if amount < 0:
            raise ValueError("Shift miktarı negatif olamaz.")

        result = (value << amount) & self.mask
        carry = (
            (value >> (self.width - amount)) & 1
            if 0 < amount <= self.width else 0
        )

        return self._record(
            "SHL",
            {"value": value, "amount": amount},
            {
                "result": result,
                "carry": carry,
                "bits": self._bits(result)
            }
        )

    def shift_right(self, value, amount=1):
        value = int(value) & self.mask
        amount = int(amount)

        if amount < 0:
            raise ValueError("Shift miktarı negatif olamaz.")

        carry = (
            (value >> (amount - 1)) & 1
            if 0 < amount <= self.width else 0
        )

        result = value >> amount

        return self._record(
            "SHR",
            {"value": value, "amount": amount},
            {
                "result": result,
                "carry": carry,
                "bits": self._bits(result)
            }
        )

    # ==================================================
    # ADDERS
    # ==================================================

    @staticmethod
    def half_adder(a, b):
        a, b = int(bool(a)), int(bool(b))
        return {
            "sum": a ^ b,
            "carry": a & b
        }

    @staticmethod
    def full_adder(a, b, carry_in=0):
        a = int(bool(a))
        b = int(bool(b))
        carry_in = int(bool(carry_in))

        total = a + b + carry_in

        return {
            "sum": total & 1,
            "carry": (total >> 1) & 1
        }

    def binary_adder(self, a, b, carry_in=0):
        a = int(a) & self.mask
        b = int(b) & self.mask
        carry_in = int(bool(carry_in))

        full = a + b + carry_in
        result = full & self.mask

        return self._record(
            "BINARY_ADDER",
            {"a": a, "b": b, "carry_in": carry_in},
            {
                "result": result,
                "carry": int(full > self.mask),
                "zero": int(result == 0),
                "bits": self._bits(result)
            }
        )

    # ==================================================
    # ALU
    # ==================================================

    def alu(self, operation, a, b=0):
        operation = str(operation).upper()
        a = int(a) & self.mask
        b = int(b) & self.mask

        carry = 0
        overflow = 0

        if operation == "ADD":
            full = a + b
            result = full & self.mask
            carry = int(full > self.mask)

            sign = 1 << (self.width - 1)
            overflow = int(
                bool((~(a ^ b) & (a ^ result)) & sign)
            )

        elif operation == "SUB":
            result = (a - b) & self.mask
            carry = int(a < b)

            sign = 1 << (self.width - 1)
            overflow = int(
                bool(((a ^ b) & (a ^ result)) & sign)
            )

        elif operation == "AND":
            result = a & b

        elif operation == "OR":
            result = a | b

        elif operation == "XOR":
            result = a ^ b

        elif operation == "NOT":
            result = (~a) & self.mask

        elif operation == "SHL":
            result = (a << b) & self.mask
            if 0 < b <= self.width:
                carry = (a >> (self.width - b)) & 1

        elif operation == "SHR":
            result = a >> b
            if 0 < b <= self.width:
                carry = (a >> (b - 1)) & 1

        elif operation == "MUL":
            full = a * b
            result = full & self.mask
            carry = int(full > self.mask)

        elif operation == "CMP":
            result = (a - b) & self.mask
            carry = int(a < b)

        else:
            raise ValueError(
                f"Desteklenmeyen ALU işlemi: {operation}"
            )

        sign_bit = 1 << (self.width - 1)

        flags = {
            "CF": int(bool(carry)),
            "ZF": int(result == 0),
            "SF": int(bool(result & sign_bit)),
            "OF": int(bool(overflow)),
            "PF": int(
                bin(result & 0xFF).count("1") % 2 == 0
            )
        }

        return self._record(
            "ALU",
            {"operation": operation, "a": a, "b": b},
            {
                "result": result,
                "binary": format(result, f"0{self.width}b"),
                "flags": flags
            }
        )

    # ==================================================
    # SEQUENTIAL LOGIC
    # ==================================================

    def d_flip_flop(self, name, d, clock=True):
        name = str(name).upper()

        if clock:
            self.flip_flops[name] = int(bool(d))

        return self.flip_flops.get(name, 0)

    def jk_flip_flop(self, name, j, k, clock=True):
        name = str(name).upper()
        current = self.flip_flops.get(name, 0)

        if clock:
            j, k = int(bool(j)), int(bool(k))

            if j == 0 and k == 0:
                result = current
            elif j == 0 and k == 1:
                result = 0
            elif j == 1 and k == 0:
                result = 1
            else:
                result = 1 - current

            self.flip_flops[name] = result

        return self.flip_flops.get(name, 0)

    def register_write(self, name, value, enable=True):
        name = str(name).upper()

        if enable:
            self.registers[name] = int(value) & self.mask

        return self.registers.get(name, 0)

    def register_read(self, name):
        return self.registers.get(str(name).upper(), 0)

    def counter(self, name="COUNTER", reset=False, enable=True):
        name = str(name).upper()

        if reset:
            self.registers[name] = 0
        elif enable:
            self.registers[name] = (
                self.registers.get(name, 0) + 1
            ) & self.mask

        return self.registers.get(name, 0)

    # ==================================================
    # INFORMATION
    # ==================================================

    def status(self):
        return {
            "unit": "AEGIS DIGITAL LOGIC LAB",
            "width": self.width,
            "components": [
                "MUX", "DEMUX", "DECODER",
                "ENCODER", "PRIORITY_ENCODER",
                "COMPARATOR", "ZERO_DETECTOR",
                "SHL", "SHR", "HALF_ADDER",
                "FULL_ADDER", "ALU",
                "D_FLIP_FLOP", "JK_FLIP_FLOP",
                "REGISTER", "COUNTER"
            ],
            "history_count": len(self.history)
        }

    def get_history(self):
        return list(self.history)

def _aegis_nasm_mux_route(self, source, engine=None):
    """Route a lab analysis request through the native NASM x86-64 MUX."""
    if engine is None:
        from ai_engine.threat_engine_bridge import ThreatEngineBridge
        engine = ThreatEngineBridge()

    route = engine.select_analysis_path(source)

    self.last_mux_route = dict(route)
    return dict(route)


# Expose the native MUX selector through the digital logic laboratory.
DigitalLogicLab.route_analysis = _aegis_nasm_mux_route

