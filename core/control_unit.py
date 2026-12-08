
from copy import deepcopy


class ControlUnit:
    """
    AEGIS AI - CPU CONTROL UNIT

    Instruction Fetch
    Instruction Decoder
    ALU Control
    MUX Control
    Register File Control
    Memory Control
    Branch Control
    Flag Control
    Micro-operation Sequencer
    """

    def __init__(self):
        self.current_instruction = None
        self.current_opcode = None

        self.instruction_register = None
        self.fetch_address = None

        self.control_signals = {}
        self.micro_operations = []
        self.history = []
        self.instruction_count = 0

        self.opcode_table = {
            "MOV": "DATA_TRANSFER",
            "LOAD": "MEMORY_READ",
            "STORE": "MEMORY_WRITE",

            "ADD": "ARITHMETIC",
            "SUB": "ARITHMETIC",
            "MUL": "ARITHMETIC",
            "DIV": "ARITHMETIC",
            "MOD": "ARITHMETIC",

            "AND": "LOGICAL",
            "OR": "LOGICAL",
            "XOR": "LOGICAL",
            "NOT": "LOGICAL",
            "TEST": "COMPARISON",

            "SHL": "SHIFT",
            "SHR": "SHIFT",

            "CMP": "COMPARISON",

            "INC": "ARITHMETIC",
            "DEC": "ARITHMETIC",
            "NEG": "ARITHMETIC",

            "PUSH": "STACK",
            "POP": "STACK",

            "CALL": "CONTROL_TRANSFER",
            "RET": "CONTROL_TRANSFER",

            "JMP": "BRANCH",
            "JE": "BRANCH",
            "JZ": "BRANCH",
            "JNE": "BRANCH",
            "JNZ": "BRANCH",
            "JC": "BRANCH",
            "JNC": "BRANCH",
            "JS": "BRANCH",
            "JNS": "BRANCH",
            "JO": "BRANCH",
            "JNO": "BRANCH",
            "JL": "BRANCH",
            "JGE": "BRANCH",

            "NOP": "CONTROL",
            "HLT": "CONTROL"
        }

    # ==================================================
    # INSTRUCTION FETCH
    # ==================================================

    def fetch_instruction(self, instruction, address):
        if instruction is None:
            raise ValueError("Fetch edilecek komut bulunamadı.")

        if isinstance(instruction, dict):
            opcode = str(
                instruction.get("opcode", "")
            ).upper()

            operands = list(
                instruction.get("operands", [])
            )

            fetched = (opcode, *operands)

        elif isinstance(instruction, (tuple, list)):
            if not instruction:
                raise ValueError("Fetch edilecek komut boş.")

            fetched = tuple(instruction)

        else:
            raise TypeError("Geçersiz komut formatı.")

        address = int(address)

        self.fetch_address = address
        self.instruction_register = fetched

        record = {
            "stage": "FETCH",
            "address": address,
            "instruction": deepcopy(fetched)
        }

        self.history.append(record)

        return fetched

    # ==================================================
    # INSTRUCTION DECODER
    # ==================================================

    def decode(self, instruction):
        if not instruction:
            raise ValueError("Instruction boş olamaz.")

        if isinstance(instruction, dict):
            opcode = str(
                instruction.get("opcode", "")
            ).upper()

            operands = list(
                instruction.get("operands", [])
            )

            instruction = (opcode, *operands)

        else:
            instruction = tuple(instruction)

            if not instruction:
                raise ValueError("Instruction boş olamaz.")

            opcode = str(instruction[0]).upper()

        if opcode not in self.opcode_table:
            raise ValueError(
                f"Desteklenmeyen instruction: {opcode}"
            )

        self.current_instruction = tuple(instruction)
        self.current_opcode = opcode
        self.instruction_count += 1

        decoded = {
            "opcode": opcode,
            "category": self.opcode_table[opcode],
            "operands": list(instruction[1:]),
            "operand_count": len(instruction) - 1
        }

        self.history.append({
            "stage": "DECODE",
            "instruction": deepcopy(decoded)
        })

        return decoded

    # ==================================================
    # MAIN CONTROL SIGNAL GENERATOR
    # ==================================================

    def generate_control_signals(
        self,
        instruction,
        decoded=None
    ):
        if decoded is None:
            decoded = self.decode(instruction)

        opcode = decoded["opcode"]

        signals = {
            "reg_write": False,
            "reg_read": False,

            "alu_src": "REGISTER",
            "alu_operation": "NONE",
            "alu_enable": False,

            "memory_read": False,
            "memory_write": False,

            "stack_enable": False,

            "branch": False,
            "branch_condition": "NONE",

            "jump": False,
            "call": False,
            "return": False,

            "flag_write": False,

            "pc_write": True,
            "halt": False,

            "mux": {
                "alu_input_a": "REGISTER",
                "alu_input_b": "REGISTER",
                "writeback": "ALU",
                "pc_source": "SEQUENTIAL"
            }
        }

        # DATA TRANSFER
        if opcode == "MOV":
            signals["reg_write"] = True
            signals["reg_read"] = True
            signals["alu_src"] = "IMMEDIATE_OR_REGISTER"
            signals["mux"]["writeback"] = "DATA"

        # MEMORY
        elif opcode == "LOAD":
            signals["memory_read"] = True
            signals["reg_write"] = True
            signals["mux"]["writeback"] = "MEMORY"

        elif opcode == "STORE":
            signals["memory_write"] = True
            signals["reg_read"] = True

        # ARITHMETIC
        elif opcode in (
            "ADD", "SUB", "MUL", "DIV", "MOD",
            "INC", "DEC", "NEG"
        ):
            signals["alu_enable"] = True
            signals["alu_operation"] = opcode
            signals["reg_write"] = True
            signals["reg_read"] = True
            signals["flag_write"] = True

        # LOGIC
        elif opcode in ("AND", "OR", "XOR", "NOT", "TEST"):
            signals["alu_enable"] = True
            signals["alu_operation"] = opcode
            signals["reg_read"] = True
            signals["flag_write"] = True

            if opcode != "TEST":
                signals["reg_write"] = True

        # SHIFT
        elif opcode in ("SHL", "SHR"):
            signals["alu_enable"] = True
            signals["alu_operation"] = opcode
            signals["reg_write"] = True
            signals["reg_read"] = True
            signals["flag_write"] = True

        # COMPARISON
        elif opcode == "CMP":
            signals["alu_enable"] = True
            signals["alu_operation"] = "SUB"
            signals["reg_read"] = True
            signals["flag_write"] = True

        # STACK
        elif opcode in ("PUSH", "POP"):
            signals["stack_enable"] = True

            if opcode == "PUSH":
                signals["memory_write"] = True
                signals["reg_read"] = True
            else:
                signals["memory_read"] = True
                signals["reg_write"] = True

        # BRANCH
        elif opcode in (
            "JMP", "JE", "JZ", "JNE", "JNZ",
            "JC", "JNC", "JS", "JNS",
            "JO", "JNO", "JL", "JGE"
        ):
            signals["branch"] = True
            signals["jump"] = True
            signals["mux"]["pc_source"] = "BRANCH_TARGET"

            conditions = {
                "JMP": "ALWAYS",
                "JE": "ZERO",
                "JZ": "ZERO",
                "JNE": "NOT_ZERO",
                "JNZ": "NOT_ZERO",
                "JC": "CARRY",
                "JNC": "NOT_CARRY",
                "JS": "SIGN",
                "JNS": "NOT_SIGN",
                "JO": "OVERFLOW",
                "JNO": "NOT_OVERFLOW",
                "JL": "LESS_THAN",
                "JGE": "GREATER_OR_EQUAL"
            }

            signals["branch_condition"] = conditions[opcode]

        # CALL / RETURN
        elif opcode == "CALL":
            signals["call"] = True
            signals["stack_enable"] = True
            signals["memory_write"] = True
            signals["mux"]["pc_source"] = "CALL_TARGET"

        elif opcode == "RET":
            signals["return"] = True
            signals["stack_enable"] = True
            signals["memory_read"] = True
            signals["mux"]["pc_source"] = "STACK"

        # HALT
        elif opcode == "HLT":
            signals["halt"] = True
            signals["pc_write"] = False

        self.control_signals = signals

        self.history.append({
            "stage": "CONTROL_SIGNAL_GENERATION",
            "opcode": opcode,
            "signals": deepcopy(signals)
        })

        return signals

    # ==================================================
    # ALU CONTROL
    # ==================================================

    def alu_control(self, opcode):
        opcode = str(opcode).upper()

        mapping = {
            "ADD": "ALU_ADD",
            "SUB": "ALU_SUB",
            "MUL": "ALU_MULTIPLY",
            "DIV": "ALU_DIVIDE",
            "MOD": "ALU_MODULO",

            "AND": "ALU_AND",
            "OR": "ALU_OR",
            "XOR": "ALU_XOR",
            "NOT": "ALU_NOT",

            "SHL": "ALU_SHIFT_LEFT",
            "SHR": "ALU_SHIFT_RIGHT",

            "CMP": "ALU_COMPARE",
            "TEST": "ALU_TEST",

            "INC": "ALU_INCREMENT",
            "DEC": "ALU_DECREMENT",
            "NEG": "ALU_NEGATE"
        }

        if opcode not in mapping:
            raise ValueError(
                f"ALU işlemi tanımlı değil: {opcode}"
            )

        result = {
            "opcode": opcode,
            "alu_control": mapping[opcode]
        }

        self.history.append({
            "stage": "ALU_CONTROL",
            "result": deepcopy(result)
        })

        return result

    # ==================================================
    # MUX CONTROL
    # ==================================================

    def mux_control(self, source, select):
        sources = {
            "ALU": 0,
            "MEMORY": 1,
            "DATA": 2,
            "REGISTER": 3,
            "IMMEDIATE": 4,
            "PC": 5,
            "STACK": 6,
            "BRANCH_TARGET": 7,
            "CALL_TARGET": 8
        }

        source = str(source).upper()

        if source not in sources:
            raise ValueError(
                f"Bilinmeyen MUX kaynağı: {source}"
            )

        result = {
            "mux": source,
            "select": int(select),
            "source_code": sources[source]
        }

        self.history.append({
            "stage": "MUX_CONTROL",
            "result": deepcopy(result)
        })

        return result

    # ==================================================
    # REGISTER CONTROL
    # ==================================================

    def register_control(
        self,
        source_register=None,
        destination_register=None,
        write_enable=False
    ):
        result = {
            "read_register": source_register,
            "write_register": destination_register,
            "write_enable": bool(write_enable),
            "register_file_enable": (
                source_register is not None
                or destination_register is not None
            )
        }

        self.history.append({
            "stage": "REGISTER_CONTROL",
            "result": deepcopy(result)
        })

        return result

    # ==================================================
    # MEMORY CONTROL
    # ==================================================

    def memory_control(self, operation):
        operation = str(operation).upper()

        if operation not in ("READ", "WRITE", "IDLE"):
            raise ValueError(
                "Memory operation READ, WRITE veya IDLE olmalı."
            )

        result = {
            "memory_enable": operation != "IDLE",
            "memory_read": operation == "READ",
            "memory_write": operation == "WRITE",
            "operation": operation
        }

        self.history.append({
            "stage": "MEMORY_CONTROL",
            "result": deepcopy(result)
        })

        return result

    # ==================================================
    # BRANCH CONTROL
    # ==================================================

    def branch_control(self, opcode, flags):
        opcode = str(opcode).upper()

        zero = int(flags.get("ZF", 0))
        carry = int(flags.get("CF", 0))
        sign = int(flags.get("SF", 0))
        overflow = int(flags.get("OF", 0))

        conditions = {
            "JMP": True,

            "JE": zero == 1,
            "JZ": zero == 1,

            "JNE": zero == 0,
            "JNZ": zero == 0,

            "JC": carry == 1,
            "JNC": carry == 0,

            "JS": sign == 1,
            "JNS": sign == 0,

            "JO": overflow == 1,
            "JNO": overflow == 0,

            "JL": sign != overflow,
            "JGE": sign == overflow
        }

        if opcode not in conditions:
            raise ValueError(
                f"Branch komutu desteklenmiyor: {opcode}"
            )

        result = {
            "opcode": opcode,
            "taken": conditions[opcode]
        }

        self.history.append({
            "stage": "BRANCH_CONTROL",
            "result": deepcopy(result)
        })

        return result

    # ==================================================
    # ZERO DETECTOR
    # ==================================================

    def zero_detector(self, value, width=64):
        width = int(width)

        if width <= 0:
            raise ValueError("Bit genişliği geçersiz.")

        mask = (1 << width) - 1
        value = int(value) & mask

        return {
            "input": value,
            "zero": int(value == 0),
            "non_zero": int(value != 0),
            "ZF": int(value == 0)
        }

    # ==================================================
    # MICRO-OPERATIONS
    # ==================================================

    def generate_micro_operations(
        self,
        instruction,
        decoded=None
    ):
        if decoded is None:
            decoded = self.decode(instruction)

        opcode = decoded["opcode"]

        micro_ops = {
            "MOV": [
                "FETCH_SOURCE",
                "DECODE_DESTINATION",
                "REGISTER_WRITE"
            ],

            "ADD": [
                "FETCH_OPERANDS",
                "ALU_ADD",
                "UPDATE_FLAGS",
                "REGISTER_WRITE"
            ],

            "SUB": [
                "FETCH_OPERANDS",
                "ALU_SUBTRACT",
                "UPDATE_FLAGS",
                "REGISTER_WRITE"
            ],

            "MUL": [
                "FETCH_OPERANDS",
                "ALU_MULTIPLY",
                "UPDATE_FLAGS",
                "REGISTER_WRITE"
            ],

            "DIV": [
                "FETCH_OPERANDS",
                "ALU_DIVIDE",
                "UPDATE_FLAGS",
                "REGISTER_WRITE"
            ],

            "MOD": [
                "FETCH_OPERANDS",
                "ALU_MODULO",
                "UPDATE_FLAGS",
                "REGISTER_WRITE"
            ],

            "AND": [
                "FETCH_OPERANDS",
                "ALU_AND",
                "UPDATE_FLAGS",
                "REGISTER_WRITE"
            ],

            "OR": [
                "FETCH_OPERANDS",
                "ALU_OR",
                "UPDATE_FLAGS",
                "REGISTER_WRITE"
            ],

            "XOR": [
                "FETCH_OPERANDS",
                "ALU_XOR",
                "UPDATE_FLAGS",
                "REGISTER_WRITE"
            ],

            "NOT": [
                "FETCH_OPERAND",
                "ALU_NOT",
                "UPDATE_FLAGS",
                "REGISTER_WRITE"
            ],

            "INC": [
                "FETCH_OPERAND",
                "ALU_INCREMENT",
                "UPDATE_FLAGS",
                "REGISTER_WRITE"
            ],

            "DEC": [
                "FETCH_OPERAND",
                "ALU_DECREMENT",
                "UPDATE_FLAGS",
                "REGISTER_WRITE"
            ],

            "NEG": [
                "FETCH_OPERAND",
                "ALU_NEGATE",
                "UPDATE_FLAGS",
                "REGISTER_WRITE"
            ],

            "SHL": [
                "FETCH_OPERANDS",
                "ALU_SHIFT_LEFT",
                "UPDATE_FLAGS",
                "REGISTER_WRITE"
            ],

            "SHR": [
                "FETCH_OPERANDS",
                "ALU_SHIFT_RIGHT",
                "UPDATE_FLAGS",
                "REGISTER_WRITE"
            ],

            "LOAD": [
                "FETCH_ADDRESS",
                "MEMORY_READ",
                "REGISTER_WRITE"
            ],

            "STORE": [
                "FETCH_ADDRESS",
                "FETCH_SOURCE",
                "MEMORY_WRITE"
            ],

            "PUSH": [
                "DECREMENT_STACK_POINTER",
                "MEMORY_WRITE"
            ],

            "POP": [
                "MEMORY_READ",
                "REGISTER_WRITE",
                "INCREMENT_STACK_POINTER"
            ],

            "CMP": [
                "FETCH_OPERANDS",
                "ALU_SUBTRACT",
                "UPDATE_FLAGS"
            ],

            "TEST": [
                "FETCH_OPERANDS",
                "ALU_AND",
                "UPDATE_FLAGS"
            ],

            "JMP": [
                "FETCH_TARGET",
                "UPDATE_PROGRAM_COUNTER"
            ],

            "CALL": [
                "SAVE_RETURN_ADDRESS",
                "PUSH_RETURN_ADDRESS",
                "UPDATE_PROGRAM_COUNTER"
            ],

            "RET": [
                "POP_RETURN_ADDRESS",
                "UPDATE_PROGRAM_COUNTER"
            ],

            "HLT": [
                "STOP_PROCESSOR"
            ],

            "NOP": [
                "NO_OPERATION"
            ]
        }

        branch_ops = {
            "JE", "JZ", "JNE", "JNZ",
            "JC", "JNC", "JS", "JNS",
            "JO", "JNO", "JL", "JGE"
        }

        if opcode in branch_ops:
            result = [
                "FETCH_TARGET",
                "EVALUATE_BRANCH_CONDITION",
                "UPDATE_PROGRAM_COUNTER_IF_TAKEN"
            ]
        else:
            result = micro_ops.get(
                opcode,
                ["DECODE_INSTRUCTION", "EXECUTE_OPERATION"]
            )

        self.micro_operations = list(result)

        self.history.append({
            "stage": "MICRO_OPERATIONS",
            "opcode": opcode,
            "operations": list(result)
        })

        return list(result)

    # ==================================================
    # COMPLETE CONTROL CYCLE
    # ==================================================

    def execute_control_cycle(self, instruction, address=None):
        # FETCH
        if address is not None:
            instruction = self.fetch_instruction(
                instruction,
                address
            )

        # DECODE: yalnızca bir kez
        decoded = self.decode(instruction)

        # CONTROL SIGNAL GENERATION
        signals = self.generate_control_signals(
            instruction,
            decoded=decoded
        )

        opcode = decoded["opcode"]

        # ALU CONTROL
        alu = None

        if signals["alu_enable"]:
            alu_opcode = signals["alu_operation"]
            alu = self.alu_control(alu_opcode)

        # MICRO-OPERATIONS
        micro_ops = self.generate_micro_operations(
            instruction,
            decoded=decoded
        )

        result = {
            "instruction": deepcopy(decoded),
            "control_signals": deepcopy(signals),
            "alu_control": deepcopy(alu),
            "micro_operations": list(micro_ops)
        }

        self.history.append({
            "stage": "CONTROL_CYCLE_COMPLETED",
            "opcode": opcode,
            "result": deepcopy(result)
        })

        return result

    # ==================================================
    # STATUS
    # ==================================================

    def status(self):
        return {
            "unit": "AEGIS CONTROL UNIT",
            "status": "READY",
            "instructions_decoded": self.instruction_count,
            "current_opcode": self.current_opcode,
            "instruction_register": deepcopy(
                self.instruction_register
            ),
            "fetch_address": self.fetch_address,
            "control_signals": deepcopy(self.control_signals),
            "micro_operations": list(self.micro_operations),
            "history_count": len(self.history)
        }

    # ==================================================
    # HISTORY
    # ==================================================

    def get_history(self):
        return deepcopy(self.history)

    def clear_history(self):
        self.history.clear()
        self.instruction_count = 0

        self.current_instruction = None
        self.current_opcode = None

        self.instruction_register = None
        self.fetch_address = None

        self.control_signals = {}
        self.micro_operations = []


if __name__ == "__main__":
    import json

    control = ControlUnit()

    test_program = [
        ("MOV", "RAX", 10),
        ("ADD", "RAX", "RBX"),
        ("CMP", "RAX", 10),
        ("JE", "equal"),
        ("LOAD", "RCX", 100),
        ("PUSH", "RAX"),
        ("POP", "RDX"),
        ("JC", "carry"),
        ("HLT",)
    ]

    for address, instruction in enumerate(test_program):
        try:
            result = control.execute_control_cycle(
                instruction,
                address=address
            )

            print(json.dumps(
                result,
                indent=2,
                ensure_ascii=False
            ))

        except (ValueError, TypeError) as error:
            print(f"Kontrol hatası: {error}")

    print("\nCONTROL UNIT STATUS")

    print(json.dumps(
        control.status(),
        indent=2,
        ensure_ascii=False
    ))
