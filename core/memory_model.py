
from collections import OrderedDict
from threading import RLock


MASK64 = 0xFFFFFFFFFFFFFFFF


class AegisMemory:

    def __init__(
        self,
        ram_size=1024 * 1024,
        cache_capacity=64,
        cache_line_size=8
    ):
        if ram_size <= 0:
            raise ValueError("RAM boyutu pozitif olmalıdır.")

        if cache_capacity <= 0 or cache_line_size <= 0:
            raise ValueError("Cache parametreleri pozitif olmalıdır.")

        self.ram_size = ram_size
        self.cache_capacity = cache_capacity
        self.cache_line_size = cache_line_size

        self.ram = bytearray(ram_size)
        self.cache = OrderedDict()

        self.lock = RLock()

        self.stats = {
            "cache_hits": 0,
            "cache_misses": 0,
            "ram_reads": 0,
            "ram_writes": 0,
            "cache_evictions": 0
        }

    def _validate_address(self, address, size=1):
        address = int(address)
        size = int(size)

        if address < 0 or size <= 0:
            raise ValueError("Geçersiz bellek adresi veya boyutu.")

        if address + size > self.ram_size:
            raise MemoryError("RAM adres sınırı aşıldı.")

        return address, size

    def _line_address(self, address):
        return address // self.cache_line_size

    def _cache_insert(self, line, data):
        if line in self.cache:
            self.cache.move_to_end(line)

        self.cache[line] = data

        if len(self.cache) > self.cache_capacity:
            self.cache.popitem(last=False)
            self.stats["cache_evictions"] += 1

    def read(self, address, size=8):
        address, size = self._validate_address(address, size)

        with self.lock:
            result = bytearray()

            for offset in range(size):
                current = address + offset
                line = self._line_address(current)

                if line in self.cache:
                    self.stats["cache_hits"] += 1
                    self.cache.move_to_end(line)

                    line_data = self.cache[line]
                else:
                    self.stats["cache_misses"] += 1
                    self.stats["ram_reads"] += 1

                    start = line * self.cache_line_size
                    end = min(
                        start + self.cache_line_size,
                        self.ram_size
                    )

                    line_data = bytes(self.ram[start:end])
                    self._cache_insert(line, line_data)

                line_offset = current % self.cache_line_size
                result.append(line_data[line_offset])

            return bytes(result)

    def write(self, address, data):
        if isinstance(data, int):
            data = int(data).to_bytes(
                8, byteorder="little", signed=False
            )

        data = bytes(data)
        address, size = self._validate_address(address, len(data))

        with self.lock:
            self.ram[address:address + size] = data
            self.stats["ram_writes"] += 1

            first_line = self._line_address(address)
            last_line = self._line_address(address + size - 1)

            for line in range(first_line, last_line + 1):
                start = line * self.cache_line_size
                end = min(
                    start + self.cache_line_size,
                    self.ram_size
                )

                self._cache_insert(
                    line,
                    bytes(self.ram[start:end])
                )

            return True

    def read_int(self, address, size=8):
        data = self.read(address, size)

        return int.from_bytes(
            data,
            byteorder="little",
            signed=False
        )

    def write_int(self, address, value, size=8):
        value = int(value)

        if value < 0 or value >= (1 << (size * 8)):
            raise OverflowError("Değer belirtilen boyuta sığmıyor.")

        data = value.to_bytes(
            size,
            byteorder="little",
            signed=False
        )

        return self.write(address, data)

    def flush_cache(self):
        with self.lock:
            self.cache.clear()

    def statistics(self):
        with self.lock:
            accesses = (
                self.stats["cache_hits"]
                + self.stats["cache_misses"]
            )

            hit_rate = (
                self.stats["cache_hits"] / accesses
                if accesses else 0
            )

            return {
                **self.stats,
                "cache_entries": len(self.cache),
                "cache_capacity": self.cache_capacity,
                "ram_size": self.ram_size,
                "cache_hit_rate": round(hit_rate, 4)
            }

    def reset_statistics(self):
        with self.lock:
            for key in self.stats:
                self.stats[key] = 0
