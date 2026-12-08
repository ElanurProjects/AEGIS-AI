
from dataclasses import dataclass
from typing import Any


@dataclass
class DecodedInstruction:
    opcode: str
    operands: tuple
    address: int


class FetchDecodeExecute:

    def __init__(self, cpu, instruction_memory=None):
        self.cpu = cpu
        self.instruction_memory = instruction_memory or []

        self.pc = 0
        self.current_instruction = None
        self.decoded_instruction = None

        self.cycles = 0
        self.fetch_count = 0
        self.decode_count = 0
        self.execute_count = 0

        self.history = []

    def load_program(self, program):
        self.instruction_memory = list(program)
        self.reset()

    def reset(self):
        self.pc = 0
        self.current_instruction = None
        self.decoded_instruction = None
        self.cycles = 0
        self.fetch_count = 0
        self.decode_count = 0
        self.execute_count = 0
        self.history = []

    def fetch(self):
        if not 0 <= self.pc < len(self.instruction_memory):
            return None

        instruction = self.instruction_memory[self.pc]

        self.current_instruction = instruction
        self.fetch_count += 1

        self.history.append({
            "stage": "FETCH",
            "pc": self.pc,
            "instruction": list(instruction)
        })

        return instruction

    def decode(self):
        if self.current_instruction is None:
            raise RuntimeError("Önce FETCH yapılmalıdır.")

        instruction = self.current_instruction

        decoded = DecodedInstruction(
            opcode=str(instruction[0]).upper(),
            operands=tuple(instruction[1:]),
            address=self.pc
        )

        self.decoded_instruction = decoded
        self.decode_count += 1

        self.history.append({
            "stage": "DECODE",
            "pc": self.pc,
            "opcode": decoded.opcode,
            "operands": list(decoded.operands)
        })

        return decoded

    def execute(self):
        if self.decoded_instruction is None:
            raise RuntimeError("Önce DECODE yapılmalıdır.")

        decoded = self.decoded_instruction

        result = self.cpu.run_instruction(
            (decoded.opcode, *decoded.operands)
        )

        self.execute_count += 1

        self.history.append({
            "stage": "EXECUTE",
            "pc": decoded.address,
            "opcode": decoded.opcode,
            "result": result
        })

        self.pc += 1
        self.cycles += 1

        self.current_instruction = None
        self.decoded_instruction = None

        return result

    def run(self, program=None):
        if program is not None:
            self.load_program(program)

        results = []

        while self.pc < len(self.instruction_memory):
            self.fetch()
            self.decode()
            results.append(self.execute())

        return {
            "success": True,
            "cycles": self.cycles,
            "fetch_count": self.fetch_count,
            "decode_count": self.decode_count,
            "execute_count": self.execute_count,
            "history": self.history,
            "results": results
        }
