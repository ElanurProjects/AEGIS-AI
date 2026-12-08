
class AddressingModes:

    def __init__(self, registers):
        self.registers = registers

    def resolve(self, operand):
        if isinstance(operand, int):
            return operand

        if isinstance(operand, str):
            name = operand.upper()

            if name in self.registers:
                return self.registers[name]

            raise ValueError(f"Geçersiz operand: {operand}")

        if not isinstance(operand, tuple):
            raise TypeError("Geçersiz adresleme biçimi")

        mode = operand[0].upper()

        # Immediate: sabit değer
        if mode == "IMM":
            return int(operand[1])

        # Register: register değeri
        if mode == "REG":
            return self.registers[operand[1].upper()]

        # Direct: doğrudan bellek adresi
        if mode == "DIRECT":
            return int(operand[1])

        # Base + displacement
        if mode == "BASE":
            register = operand[1].upper()
            displacement = int(operand[2])

            return (
                self.registers[register] + displacement
            )

        # Base + Index * Scale + Displacement
        if mode == "INDEX":
            base = operand[1].upper()
            index = operand[2].upper()
            scale = int(operand[3])
            displacement = int(operand[4])

            if scale not in (1, 2, 4, 8):
                raise ValueError("Geçersiz index scale")

            return (
                self.registers[base]
                + self.registers[index] * scale
                + displacement
            )

        raise ValueError(
            f"Desteklenmeyen adresleme modu: {mode}"
        )

    def modes(self):
        return [
            "IMMEDIATE",
            "REGISTER",
            "DIRECT",
            "BASE + DISPLACEMENT",
            "INDEXED",
            "BASE + INDEX * SCALE + DISPLACEMENT"
        ]
