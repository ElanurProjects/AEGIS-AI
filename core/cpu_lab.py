
from threading import RLock

from assembly.nasm_engine import NASMEngine
from core.memory_lab import MemoryLab
from core.stack_lab import StackLab
from core.control_unit import ControlUnit
from core.digital_logic_lab import DigitalLogicLab


class CPULab:
    """
    AEGIS AI - ASSEMBLY CENTERED CPU LAB

    NASM x86-64 Engine
    Register File
    Flags
    Fetch-Decode-Execute
    Stack
    Memory
    Control Unit
    Digital Logic
    Conditional Branches
    """

    REGISTERS = (
        "RAX", "RBX", "RCX", "RDX",
        "RSI", "RDI", "RBP", "RSP",
        "R8", "R9", "R10", "R11",
        "R12", "R13", "R14", "R15"
    )

    CONDITIONAL_BRANCHES = {
        "JE", "JZ",
        "JNE", "JNZ",
        "JC", "JB", "JNAE",
        "JNC", "JAE", "JNB",
        "JS", "JNS",
        "JO", "JNO",
        "JL", "JNGE",
        "JGE", "JNL"
    }

    def __init__(
        self,
        memory=None,
        engine=None,
        control_unit=None,
        digital_logic=None
    ):
        self.lock = RLock()

        self.engine = engine or NASMEngine()
        self.memory = memory or MemoryLab()
        self.control_unit = control_unit or ControlUnit()
        self.digital_logic = digital_logic or DigitalLogicLab(64)

        self.stack = StackLab(
            self.memory,
            stack_start=min(
                0x100000,
                self.memory.ram_size - 8
            )
        )

        self.reset()

    # ==================================================
    # RESET
    # ==================================================

    def reset(self):
        self.registers = {
            name: 0 for name in self.REGISTERS
        }

        stack_start = min(
            0x100000,
            self.memory.ram_size - 8
        )

        self.registers["RSP"] = stack_start
        self.registers["RBP"] = stack_start

        self.flags = {
            "CF": 0,
            "ZF": 0,
            "SF": 0,
            "OF": 0,
            "PF": 0
        }

        self.pc = 0
        self.halted = False
        self.cycles = 0
        self.instruction_count = 0

        self.history = []
        self.labels = {}

        self.stack.reset()

    # ==================================================
    # REGISTER ACCESS
    # ==================================================

    def read_register(self, name):
        name = str(name).upper()

        if name not in self.registers:
            raise KeyError(f"Register bulunamadi: {name}")

        return self.registers[name]

    def write_register(self, name, value):
        name = str(name).upper()

        if name not in self.registers:
            raise KeyError(f"Register bulunamadi: {name}")

        self.registers[name] = int(value) & ((1 << 64) - 1)

        return self.registers[name]

    # ==================================================
    # FLAGS
    # ==================================================

    def _update_result_flags(self, result):
        result = int(result) & ((1 << 64) - 1)

        zero = self.digital_logic.zero_detector(result)

        self.flags["ZF"] = int(zero["zero_flag"])
        self.flags["SF"] = (result >> 63) & 1
        self.flags["PF"] = int(
            bin(result & 0xFF).count("1") % 2 == 0
        )

    def _update_compare_flags(self, left, right):
        mask = (1 << 64) - 1
        sign_bit = 1 << 63

        left = int(left) & mask
        right = int(right) & mask

        result = (left - right) & mask

        self.flags["CF"] = int(left < right)
        self.flags["ZF"] = int(result == 0)
        self.flags["SF"] = int(bool(result & sign_bit))

        overflow = (
            ((left ^ right) & (left ^ result) & sign_bit) != 0
        )

        self.flags["OF"] = int(overflow)
        self.flags["PF"] = int(
            bin(result & 0xFF).count("1") % 2 == 0
        )

        return result

    def _branch_taken(self, opcode):
        opcode = str(opcode).upper()

        cf = self.flags["CF"]
        zf = self.flags["ZF"]
        sf = self.flags["SF"]
        of = self.flags["OF"]

        conditions = {
            "JE": zf == 1,
            "JZ": zf == 1,

            "JNE": zf == 0,
            "JNZ": zf == 0,

            "JC": cf == 1,
            "JB": cf == 1,
            "JNAE": cf == 1,

            "JNC": cf == 0,
            "JAE": cf == 0,
            "JNB": cf == 0,

            "JS": sf == 1,
            "JNS": sf == 0,

            "JO": of == 1,
            "JNO": of == 0,

            "JL": sf != of,
            "JNGE": sf != of,

            "JGE": sf == of,
            "JNL": sf == of
        }

        if opcode not in conditions:
            raise ValueError(
                f"Desteklenmeyen dallanma komutu: {opcode}"
            )

        return conditions[opcode]

    # ==================================================
    # OPERAND RESOLUTION
    # ==================================================

    def _value(self, operand):
        if isinstance(operand, bool):
            return int(operand)

        if isinstance(operand, int):
            return operand

        if isinstance(operand, str):
            name = operand.upper()

            if name in self.registers:
                return self.read_register(name)

            try:
                return int(operand, 0)
            except ValueError:
                raise ValueError(
                    f"Cozumlenemeyen operand: {operand}"
                )

        if isinstance(operand, (tuple, list)):
            if not operand:
                raise ValueError("Operand bos olamaz.")

            mode = str(operand[0]).upper()

            if mode == "IMM":
                return int(operand[1])

            if mode == "REG":
                return self.read_register(operand[1])

            if mode == "DIRECT":
                return self.memory.read_int(
                    int(operand[1])
                )

            if mode == "BASE":
                address = (
                    self.read_register(operand[1])
                    + int(operand[2])
                )

                return self.memory.read_int(address)

            if mode == "INDEX":
                address = (
                    self.read_register(operand[1])
                    + self.read_register(operand[2])
                    * int(operand[3])
                    + int(operand[4])
                )

                return self.memory.read_int(address)

        raise TypeError(f"Gecersiz operand: {operand}")

    # ==================================================
    # NASM ENGINE ADAPTER
    # ==================================================

    def _execute_assembly(self, opcode, a, b=0):
        if self.engine is None:
            raise RuntimeError(
                "NASM motoru baslatilmamis."
            )

        result = self.engine.execute(
            opcode,
            int(a),
            int(b)
        )

        if isinstance(result, dict):
            if result.get("success") is False:
                raise RuntimeError(
                    result.get(
                        "error",
                        "NASM islemi basarisiz."
                    )
                )

            if "result" in result:
                return int(result["result"])

            if "value" in result:
                return int(result["value"])

        if isinstance(result, bool):
            raise RuntimeError(
                "NASM motoru beklenmeyen boolean sonuc dondurdu."
            )

        return int(result)

    # ==================================================
    # CONTROL UNIT - FETCH / DECODE / CONTROL
    # ==================================================

    def _control(self, opcode, operands, address=None):
        if opcode == "LABEL":
            return None

        instruction = (opcode, *operands)

        if address is None:
            address = self.pc

        if hasattr(
            self.control_unit,
            "execute_control_cycle"
        ):
            return self.control_unit.execute_control_cycle(
                instruction,
                address=address
            )

        if hasattr(self.control_unit, "decode"):
            return self.control_unit.decode(instruction)

        return None

    # ==================================================
    # STACK
    # ==================================================

    def _push(self, value):
        result = self.stack.push(int(value))
        self.registers["RSP"] = self.stack.sp
        return result

    def _pop(self):
        value = self.stack.pop()
        self.registers["RSP"] = self.stack.sp
        return value

    # ==================================================
    # MEMORY
    # ==================================================

    def _load(self, destination, address):
        value = self.memory.read_int(
            int(address),
            size=8
        )

        self.write_register(destination, value)
        return value

    def _store(self, address, value):
        return self.memory.write_int(
            int(address),
            int(value),
            size=8
        )

    # ==================================================
    # LABELS
    # ==================================================

    def _build_labels(self, program):
        labels = {}

        for index, instruction in enumerate(program):
            if isinstance(instruction, str):
                line = instruction.strip()

                if line.endswith(":"):
                    labels[line[:-1].upper()] = index

            elif isinstance(instruction, dict):
                if str(
                    instruction.get("opcode", "")
                ).upper() == "LABEL":

                    label = instruction.get("name")

                    if label:
                        labels[str(label).upper()] = index

        self.labels = labels

    def _target(self, value):
        if isinstance(value, str):
            name = value.upper()

            if name in self.labels:
                return self.labels[name]

            try:
                return int(value, 0)
            except ValueError:
                raise ValueError(
                    f"Etiket bulunamadi: {value}"
                )

        return int(value)

    # ==================================================
    # INSTRUCTION NORMALIZATION
    # ==================================================

    @staticmethod
    def _normalize(instruction):
        if isinstance(instruction, dict):
            opcode = str(
                instruction.get("opcode", "")
            ).upper()

            operands = list(
                instruction.get("operands", [])
            )

            if not opcode:
                raise ValueError("Instruction opcode eksik.")

            return opcode, operands

        if isinstance(instruction, str):
            line = instruction.strip()

            if not line or line.startswith(";"):
                return "NOP", []

            if line.endswith(":"):
                return "LABEL", [line[:-1]]

            parts = line.replace(",", " ").split()

            if not parts:
                return "NOP", []

            return parts[0].upper(), parts[1:]

        if isinstance(instruction, (tuple, list)):
            if not instruction:
                raise ValueError("Instruction bos olamaz.")

            return (
                str(instruction[0]).upper(),
                list(instruction[1:])
            )

        raise TypeError(
            "Desteklenmeyen instruction tipi."
        )

    # ==================================================
    # SINGLE INSTRUCTION EXECUTION
    # ==================================================

    def run_instruction(self, instruction, address=None):
        with self.lock:
            opcode, operands = self._normalize(instruction)

            if opcode == "LABEL":
                return {
                    "opcode": opcode,
                    "executed": False
                }

            if address is None:
                address = self.pc

            # FETCH -> DECODE -> CONTROL SIGNALS
            control_result = self._control(
                opcode,
                operands,
                address=address
            )

            result = None

            # ------------------------------
            # DATA TRANSFER
            # ------------------------------

            if opcode == "MOV":
                destination = str(operands[0]).upper()

                result = self.write_register(
                    destination,
                    self._value(operands[1])
                )

            # ------------------------------
            # MEMORY
            # ------------------------------

            elif opcode == "LOAD":
                result = self._load(
                    str(operands[0]).upper(),
                    self._value(operands[1])
                )

            elif opcode == "STORE":
                result = self._store(
                    self._value(operands[0]),
                    self._value(operands[1])
                )

            # ------------------------------
            # STACK
            # ------------------------------

            elif opcode == "PUSH":
                result = self._push(
                    self._value(operands[0])
                )

            elif opcode == "POP":
                result = self._pop()

                self.write_register(
                    str(operands[0]).upper(),
                    result
                )

            # ------------------------------
            # ARITHMETIC / LOGIC
            # ------------------------------

            elif opcode in (
                "ADD", "SUB", "MUL", "DIV", "MOD",
                "AND", "OR", "XOR", "SHL", "SHR"
            ):
                destination = str(operands[0]).upper()

                left = self.read_register(destination)
                right = self._value(operands[1])

                result = self._execute_assembly(
                    opcode,
                    left,
                    right
                )

                self.write_register(destination, result)
                self._update_result_flags(result)

            elif opcode in ("INC", "DEC", "NOT", "NEG"):
                destination = str(operands[0]).upper()
                value = self.read_register(destination)

                result = self._execute_assembly(
                    opcode,
                    value
                )

                self.write_register(destination, result)
                self._update_result_flags(result)

            # ------------------------------
            # COMPARE
            # ------------------------------

            elif opcode == "CMP":
                left = self._value(operands[0])
                right = self._value(operands[1])

                result = self._update_compare_flags(
                    left,
                    right
                )

            # ------------------------------
            # TEST
            # ------------------------------

            elif opcode == "TEST":
                left = self._value(operands[0])
                right = self._value(operands[1])

                result = left & right
                self._update_result_flags(result)

                self.flags["CF"] = 0
                self.flags["OF"] = 0

            # ------------------------------
            # BRANCHES
            # ------------------------------

            elif opcode == "JMP":
                result = {
                    "branch": True,
                    "taken": True,
                    "target": self._target(operands[0])
                }

            elif opcode in self.CONDITIONAL_BRANCHES:
                taken = self._branch_taken(opcode)

                result = {
                    "branch": True,
                    "taken": taken,
                    "target": self._target(operands[0])
                }

            # ------------------------------
            # CALL / RET
            # ------------------------------

            elif opcode == "CALL":
                self._push(int(address) + 1)

                result = {
                    "branch": True,
                    "taken": True,
                    "target": self._target(operands[0])
                }

            elif opcode == "RET":
                result = {
                    "branch": True,
                    "taken": True,
                    "target": self._pop()
                }

            # ------------------------------
            # CONTROL
            # ------------------------------

            elif opcode == "NOP":
                pass

            elif opcode == "HLT":
                self.halted = True

            else:
                raise ValueError(
                    f"Desteklenmeyen komut: {opcode}"
                )

            self.cycles += 1
            self.instruction_count += 1

            record = {
                "pc": int(address),
                "opcode": opcode,
                "operands": operands,
                "result": result,
                "control_unit": control_result,
                "registers": dict(self.registers),
                "flags": dict(self.flags)
            }

            self.history.append(record)

            return record

    # ==================================================
    # PROGRAM EXECUTION
    # ==================================================

    def run_program(self, program, max_steps=10000):
        with self.lock:
            if not isinstance(program, (list, tuple)):
                raise TypeError(
                    "Program list veya tuple olmalidir."
                )

            self.reset()
            self._build_labels(program)

            steps = 0

            while (
                0 <= self.pc < len(program)
                and not self.halted
                and steps < max_steps
            ):
                current_pc = self.pc
                instruction = program[current_pc]

                opcode, operands = self._normalize(
                    instruction
                )

                if opcode == "LABEL":
                    self.pc += 1
                    continue

                # Gercek program adresi Control Unit'e aktarilir.
                record = self.run_instruction(
                    instruction,
                    address=current_pc
                )

                next_pc = current_pc + 1

                if opcode == "JMP":
                    next_pc = record["result"]["target"]

                elif opcode in self.CONDITIONAL_BRANCHES:
                    if record["result"]["taken"]:
                        next_pc = record["result"]["target"]

                elif opcode in ("CALL", "RET"):
                    next_pc = record["result"]["target"]

                self.pc = next_pc
                steps += 1

            if steps >= max_steps and not self.halted:
                raise RuntimeError(
                    "Program maksimum adim sinirini asti."
                )

            return self.status()

    # ==================================================
    # STATUS
    # ==================================================

    def status(self):
        return {
            "unit": "AEGIS ASSEMBLY CPU LAB",
            "engine": "NASM x86-64",
            "pc": self.pc,
            "halted": self.halted,
            "cycles": self.cycles,
            "instruction_count": self.instruction_count,
            "registers": dict(self.registers),
            "flags": dict(self.flags),
            "stack": self.stack.status(),
            "memory": self.memory.statistics()
        }

    # ==================================================
    # HISTORY
    # ==================================================

    def get_history(self):
        return list(self.history)
