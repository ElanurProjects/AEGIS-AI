
from threading import RLock


class CPUArchitecture:
    """
    AEGIS AI - X86-64 INSPIRED CPU ARCHITECTURE

    ISA
    Register File
    Flags
    Addressing Modes
    ALU
    Instruction Decode
    Control Flow
    """

    REGISTER_NAMES = (
        "RAX", "RBX", "RCX", "RDX",
        "RSI", "RDI", "RBP", "RSP",
        "R8", "R9", "R10", "R11",
        "R12", "R13", "R14", "R15"
    )

    FLAG_NAMES = (
        "CF", "ZF", "SF", "OF", "PF"
    )

    OPCODES = {
        "MOV": "DATA_TRANSFER",
        "LOAD": "MEMORY",
        "STORE": "MEMORY",
        "PUSH": "STACK",
        "POP": "STACK",
        "ADD": "ARITHMETIC",
        "SUB": "ARITHMETIC",
        "MUL": "ARITHMETIC",
        "DIV": "ARITHMETIC",
        "INC": "ARITHMETIC",
        "DEC": "ARITHMETIC",
        "NEG": "ARITHMETIC",
        "AND": "LOGICAL",
        "OR": "LOGICAL",
        "XOR": "LOGICAL",
        "NOT": "LOGICAL",
        "SHL": "SHIFT",
        "SHR": "SHIFT",
        "CMP": "COMPARISON",
        "TEST": "COMPARISON",
        "JMP": "BRANCH",
        "JE": "BRANCH",
        "JZ": "BRANCH",
        "JNE": "BRANCH",
        "JNZ": "BRANCH",
        "JC": "BRANCH",
        "JNC": "BRANCH",
        "CALL": "CONTROL",
        "RET": "CONTROL",
        "NOP": "CONTROL",
        "HLT": "CONTROL"
    }

    def __init__(self, word_size=64):
        self.word_size = int(word_size)

        if self.word_size not in (8, 16, 32, 64):
            raise ValueError("Desteklenmeyen CPU word size.")

        self.mask = (1 << self.word_size) - 1

        self.lock = RLock()

        self.reset()

    # ==================================================
    # REGISTER FILE
    # ==================================================

    def reset(self):
        self.registers = {
            name: 0 for name in self.REGISTER_NAMES
        }

        self.flags = {
            name: 0 for name in self.FLAG_NAMES
        }

        self.registers["RSP"] = 0x100000
        self.registers["RBP"] = 0x100000

        self.pc = 0
        self.halted = False
        self.instruction_count = 0
        self.history = []

    def read_register(self, name):
        name = str(name).upper()

        if name not in self.registers:
            raise KeyError(
                f"Bilinmeyen register: {name}"
            )

        return self.registers[name]

    def write_register(self, name, value):
        name = str(name).upper()

        if name not in self.registers:
            raise KeyError(
                f"Bilinmeyen register: {name}"
            )

        value = int(value) & self.mask

        self.registers[name] = value

        return value

    # ==================================================
    # FLAGS
    # ==================================================

    def set_flag(self, name, value):
        name = str(name).upper()

        if name not in self.flags:
            raise KeyError(
                f"Bilinmeyen flag: {name}"
            )

        self.flags[name] = int(bool(value))

    def get_flag(self, name):
        name = str(name).upper()

        if name not in self.flags:
            raise KeyError(
                f"Bilinmeyen flag: {name}"
            )

        return self.flags[name]

    def update_result_flags(self, result):
        result = int(result) & self.mask

        self.set_flag("ZF", result == 0)
        self.set_flag(
            "SF",
            bool(result & (1 << (self.word_size - 1)))
        )
        self.set_flag(
            "PF",
            bin(result & 0xFF).count("1") % 2 == 0
        )

        return dict(self.flags)

    def compare(self, left, right):
        left = int(left) & self.mask
        right = int(right) & self.mask

        result = (left - right) & self.mask

        self.set_flag("ZF", left == right)
        self.set_flag("CF", left < right)
        self.set_flag(
            "SF",
            bool(result & (1 << (self.word_size - 1)))
        )

        sign_bit = 1 << (self.word_size - 1)

        overflow = bool(
            ((left ^ right) & (left ^ result) & sign_bit)
        )

        self.set_flag("OF", overflow)

        self.set_flag(
            "PF",
            bin(result & 0xFF).count("1") % 2 == 0
        )

        return result

    # ==================================================
    # ADDRESSING MODES
    # ==================================================

    def resolve_operand(self, operand, memory=None):
        if isinstance(operand, int):
            return operand & self.mask

        if isinstance(operand, str):
            name = operand.upper()

            if name in self.registers:
                return self.read_register(name)

            raise ValueError(
                f"Geçersiz operand: {operand}"
            )

        if not isinstance(operand, (tuple, list)):
            raise TypeError("Desteklenmeyen operand.")

        if not operand:
            raise ValueError("Boş addressing mode.")

        mode = str(operand[0]).upper()

        if mode == "IMM":
            return int(operand[1]) & self.mask

        if mode == "REG":
            return self.read_register(operand[1])

        if mode == "DIRECT":
            address = int(operand[1])

        elif mode == "BASE":
            address = (
                self.read_register(operand[1])
                + int(operand[2])
            )

        elif mode == "INDEX":
            address = (
                self.read_register(operand[1])
                + self.read_register(operand[2])
                * int(operand[3])
                + int(operand[4])
            )

        else:
            raise ValueError(
                f"Bilinmeyen addressing mode: {mode}"
            )

        if memory is None:
            return address

        return memory.read_int(address)

    # ==================================================
    # INSTRUCTION DECODE
    # ==================================================

    def decode(self, instruction):
        if isinstance(instruction, str):
            parts = instruction.replace(",", " ").split()

            if not parts:
                raise ValueError("Boş instruction.")

            opcode = parts[0].upper()
            operands = parts[1:]

        elif isinstance(instruction, dict):
            opcode = str(
                instruction.get("opcode", "")
            ).upper()

            operands = instruction.get("operands", [])

        else:
            raise TypeError("Geçersiz instruction formatı.")

        if opcode not in self.OPCODES:
            raise ValueError(
                f"Desteklenmeyen opcode: {opcode}"
            )

        return {
            "opcode": opcode,
            "category": self.OPCODES[opcode],
            "operands": list(operands),
            "instruction_size": 1
        }

    # ==================================================
    # ALU
    # ==================================================

    def execute_alu(self, opcode, left, right=0):
        opcode = str(opcode).upper()

        left = int(left) & self.mask
        right = int(right) & self.mask

        carry = 0
        overflow = 0

        if opcode == "ADD":
            full = left + right
            result = full & self.mask
            carry = full > self.mask

            sign = 1 << (self.word_size - 1)

            overflow = bool(
                (~(left ^ right) & (left ^ result)) & sign
            )

        elif opcode == "SUB":
            result = (left - right) & self.mask
            carry = left < right

            sign = 1 << (self.word_size - 1)

            overflow = bool(
                ((left ^ right) & (left ^ result)) & sign
            )

        elif opcode == "MUL":
            result = (left * right) & self.mask

        elif opcode == "DIV":
            if right == 0:
                raise ZeroDivisionError(
                    "CPU division by zero."
                )

            result = left // right

        elif opcode == "AND":
            result = left & right

        elif opcode == "OR":
            result = left | right

        elif opcode == "XOR":
            result = left ^ right

        elif opcode == "NOT":
            result = (~left) & self.mask

        elif opcode == "NEG":
            result = (-left) & self.mask

        elif opcode == "INC":
            result = (left + 1) & self.mask

        elif opcode == "DEC":
            result = (left - 1) & self.mask

        elif opcode == "SHL":
            result = (
                left << (right % self.word_size)
            ) & self.mask

        elif opcode == "SHR":
            result = (
                left >> (right % self.word_size)
            )

        elif opcode == "CMP":
            result = self.compare(left, right)
            return result

        elif opcode == "TEST":
            result = left & right

        else:
            raise ValueError(
                f"ALU desteklemiyor: {opcode}"
            )

        self.set_flag("CF", carry)
        self.set_flag("OF", overflow)

        self.update_result_flags(result)

        return result

    # ==================================================
    # EXECUTION
    # ==================================================

    def execute(self, instruction):
        decoded = self.decode(instruction)

        opcode = decoded["opcode"]
        operands = decoded["operands"]

        with self.lock:
            result = None

            if opcode == "NOP":
                pass

            elif opcode == "HLT":
                self.halted = True

            elif opcode == "MOV":
                destination = str(operands[0]).upper()
                value = self.resolve_operand(operands[1])

                result = self.write_register(
                    destination,
                    value
                )

            elif opcode in (
                "ADD", "SUB", "MUL", "DIV",
                "AND", "OR", "XOR", "SHL", "SHR",
                "CMP", "TEST"
            ):
                left = self.resolve_operand(operands[0])
                right = self.resolve_operand(operands[1])

                result = self.execute_alu(
                    opcode,
                    left,
                    right
                )

                if opcode not in ("CMP", "TEST"):
                    destination = str(operands[0]).upper()

                    if destination in self.registers:
                        self.write_register(
                            destination,
                            result
                        )

            elif opcode in ("INC", "DEC", "NOT", "NEG"):
                destination = str(operands[0]).upper()

                value = self.read_register(destination)

                result = self.execute_alu(
                    opcode,
                    value
                )

                self.write_register(
                    destination,
                    result
                )

            else:
                raise NotImplementedError(
                    f"{opcode} için özel execution gerekiyor."
                )

            self.instruction_count += 1

            record = {
                "instruction": opcode,
                "operands": operands,
                "result": result,
                "pc": self.pc
            }

            self.history.append(record)

            return record

    # ==================================================
    # STATUS
    # ==================================================

    def status(self):
        return {
            "architecture": "AEGIS X86-64 INSPIRED",
            "word_size": self.word_size,
            "registers": dict(self.registers),
            "flags": dict(self.flags),
            "pc": self.pc,
            "halted": self.halted,
            "instruction_count": self.instruction_count
        }

    def get_history(self):
        return list(self.history)


if __name__ == "__main__":
    cpu = CPUArchitecture()

    cpu.execute("MOV RAX 25")
    cpu.execute("MOV RBX 15")
    cpu.execute({
        "opcode": "ADD",
        "operands": ["RAX", "RBX"]
    })

    print(cpu.status())
