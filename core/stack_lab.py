class StackLab:
    """
    AEGIS AI - STACK LAB

    PUSH / POP
    RSP / RBP
    Stack boundaries
    Stack overflow protection
    """

    def __init__(
        self,
        memory,
        stack_start=0x100000,
        stack_floor=None
    ):
        self.memory = memory
        self.stack_start = min(
            int(stack_start),
            memory.ram_size - 8
        )

        if stack_floor is None:
            stack_floor = max(
                0,
                self.stack_start - 0x80000
            )

        self.stack_floor = int(stack_floor)

        if self.stack_floor < 0:
            raise ValueError("Invalid stack floor.")

        if self.stack_floor >= self.stack_start:
            raise ValueError("Invalid stack boundaries.")

        self.sp = self.stack_start
        self.bp = self.stack_start

        self.operations = []

    def reset(self):
        self.sp = self.stack_start
        self.bp = self.stack_start
        self.operations.clear()

    def push(self, value):
        next_sp = self.sp - 8

        if next_sp < self.stack_floor:
            raise OverflowError("STACK OVERFLOW")

        self.memory.write_int(
            next_sp,
            int(value),
            size=8
        )

        self.sp = next_sp

        self.operations.append({
            "operation": "PUSH",
            "address": self.sp,
            "value": int(value)
        })

        return self.sp

    def pop(self):
        if self.sp >= self.stack_start:
            raise RuntimeError("STACK UNDERFLOW")

        value = self.memory.read_int(
            self.sp,
            size=8
        )

        self.operations.append({
            "operation": "POP",
            "address": self.sp,
            "value": value
        })

        self.sp += 8

        return value

    def peek(self):
        if self.sp >= self.stack_start:
            raise RuntimeError("STACK EMPTY")

        return self.memory.read_int(
            self.sp,
            size=8
        )

    def set_base_pointer(self):
        self.bp = self.sp

        self.operations.append({
            "operation": "MOV RBP, RSP",
            "address": self.bp
        })

        return self.bp

    def restore_stack_pointer(self):
        if not (
            self.stack_floor
            <= self.bp
            <= self.stack_start
        ):
            raise RuntimeError("INVALID BASE POINTER")

        self.sp = self.bp

        self.operations.append({
            "operation": "MOV RSP, RBP",
            "address": self.sp
        })

        return self.sp

    def status(self):
        return {
            "RSP": self.sp,
            "RBP": self.bp,
            "stack_start": self.stack_start,
            "stack_floor": self.stack_floor,
            "stack_used": self.stack_start - self.sp,
            "stack_capacity": self.stack_start - self.stack_floor,
            "operations_count": len(self.operations),
            "operations": list(self.operations)
        }