from threading import RLock


class HeapLab:
    """
    AEGIS AI - HEAP MEMORY LAB

    Dynamic memory allocation
    Free memory blocks
    Memory alignment
    Block splitting
    Block coalescing
    Heap read/write
    Allocation history
    """

    def __init__(
        self,
        memory,
        heap_start=0x10000,
        heap_limit=0x80000,
        alignment=8
    ):
        self.memory = memory

        self.heap_start = int(heap_start)
        self.heap_limit = min(
            int(heap_limit),
            memory.ram_size
        )

        self.alignment = int(alignment)

        if self.heap_start < 0:
            raise ValueError("Invalid heap start.")

        if self.heap_limit <= self.heap_start:
            raise ValueError("Invalid heap boundaries.")

        if self.alignment <= 0:
            raise ValueError("Invalid alignment.")

        self.lock = RLock()

        self.free_blocks = [
            (self.heap_start, self.heap_limit - self.heap_start)
        ]

        self.allocations = {}

        self.history = []

        self.allocation_count = 0
        self.free_count = 0
        self.failed_allocations = 0

    def _align(self, size):
        return (
            (size + self.alignment - 1)
            // self.alignment
        ) * self.alignment

    def _record(self, operation, **details):
        self.history.append({
            "operation": operation,
            **details
        })

    def allocate(self, size, tag=None):
        size = int(size)

        if size <= 0:
            raise ValueError("Allocation size must be positive.")

        aligned_size = self._align(size)

        with self.lock:

            for index, block in enumerate(self.free_blocks):

                address, available_size = block

                if available_size < aligned_size:
                    continue

                remaining = available_size - aligned_size

                if remaining:
                    self.free_blocks[index] = (
                        address + aligned_size,
                        remaining
                    )
                else:
                    self.free_blocks.pop(index)

                self.allocations[address] = {
                    "address": address,
                    "size": aligned_size,
                    "requested_size": size,
                    "tag": tag
                }

                self.allocation_count += 1

                self._record(
                    "ALLOCATE",
                    address=address,
                    size=size,
                    aligned_size=aligned_size,
                    tag=tag
                )

                return address

            self.failed_allocations += 1

            self._record(
                "ALLOCATION_FAILED",
                requested_size=size
            )

            raise MemoryError("HEAP OUT OF MEMORY")

    def free(self, address):
        address = int(address)

        with self.lock:

            allocation = self.allocations.pop(
                address,
                None
            )

            if allocation is None:
                raise ValueError(
                    "Invalid address or double free."
                )

            self.free_blocks.append((
                address,
                allocation["size"]
            ))

            self.free_blocks.sort(
                key=lambda block: block[0]
            )

            self._coalesce()

            self.free_count += 1

            self._record(
                "FREE",
                address=address,
                size=allocation["size"],
                tag=allocation["tag"]
            )

            return True

    def _coalesce(self):
        if not self.free_blocks:
            return

        merged = []

        for address, size in self.free_blocks:

            if not merged:
                merged.append([address, size])
                continue

            previous = merged[-1]

            previous_end = previous[0] + previous[1]

            if previous_end == address:
                previous[1] += size
            else:
                merged.append([address, size])

        self.free_blocks = [
            (address, size)
            for address, size in merged
        ]

    def _validate_access(self, address, size):
        address = int(address)
        size = int(size)

        if size < 0:
            raise ValueError("Invalid access size.")

        if size == 0:
            return

        for allocation in self.allocations.values():

            start = allocation["address"]
            end = start + allocation["requested_size"]

            if (
                start <= address
                and address + size <= end
            ):
                return

        raise ValueError(
            "Memory access outside allocated heap block."
        )

    def write(self, address, data):
        if isinstance(data, int):
            data = bytes([data & 0xFF])
        elif isinstance(data, bytearray):
            data = bytes(data)
        elif isinstance(data, str):
            data = data.encode("utf-8")

        if not isinstance(data, bytes):
            raise TypeError("Data must be bytes, string or integer.")

        with self.lock:
            self._validate_access(address, len(data))

            self.memory.write(
                address,
                data,
                size=len(data)
            )

            self._record(
                "WRITE",
                address=int(address),
                size=len(data)
            )

            return True

    def read(self, address, size):
        size = int(size)

        with self.lock:
            self._validate_access(address, size)

            result = self.memory.read(
                address,
                size=size
            )

            self._record(
                "READ",
                address=int(address),
                size=size
            )

            return result

    def write_int(self, address, value, size=8):
        with self.lock:
            self._validate_access(address, size)

            self.memory.write_int(
                address,
                int(value),
                size=size
            )

            self._record(
                "WRITE_INT",
                address=int(address),
                value=int(value),
                size=size
            )

            return True

    def read_int(self, address, size=8):
        with self.lock:
            self._validate_access(address, size)

            value = self.memory.read_int(
                address,
                size=size
            )

            self._record(
                "READ_INT",
                address=int(address),
                value=value,
                size=size
            )

            return value

    def get_allocations(self):
        with self.lock:
            return {
                address: dict(info)
                for address, info in self.allocations.items()
            }

    def get_history(self):
        with self.lock:
            return [
                dict(item)
                for item in self.history
            ]

    def status(self):
        with self.lock:

            total_size = self.heap_limit - self.heap_start

            allocated_size = sum(
                item["size"]
                for item in self.allocations.values()
            )

            free_size = sum(
                size
                for _, size in self.free_blocks
            )

            return {
                "unit": "AEGIS HEAP LAB",
                "heap_start": self.heap_start,
                "heap_limit": self.heap_limit,
                "total_size": total_size,
                "allocated_size": allocated_size,
                "free_size": free_size,
                "allocation_count": self.allocation_count,
                "free_count": self.free_count,
                "failed_allocations": self.failed_allocations,
                "active_allocations": len(self.allocations),
                "free_blocks": [
                    {
                        "address": address,
                        "size": size
                    }
                    for address, size in self.free_blocks
                ],
                "allocations": self.get_allocations()
            }

    def reset(self):
        with self.lock:

            self.free_blocks = [
                (
                    self.heap_start,
                    self.heap_limit - self.heap_start
                )
            ]

            self.allocations.clear()
            self.history.clear()

            self.allocation_count = 0
            self.free_count = 0
            self.failed_allocations = 0


if __name__ == "__main__":

    from core.memory_lab import MemoryLab

    memory = MemoryLab()

    heap = HeapLab(memory)

    print("\n--- HEAP ALLOCATION TEST ---")

    address = heap.allocate(
        64,
        tag="TEST_BLOCK"
    )

    print("ALLOCATED ADDRESS:", hex(address))

    print("\n--- HEAP WRITE TEST ---")

    heap.write_int(
        address,
        123456789,
        size=8
    )

    print(
        "READ VALUE:",
        heap.read_int(address, size=8)
    )

    print("\n--- HEAP FREE TEST ---")

    heap.free(address)

    print("HEAP STATUS:")
    print(heap.status())

    print("\nHEAP TEST COMPLETED")