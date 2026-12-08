from collections import OrderedDict
from threading import RLock
from datetime import datetime


class MemoryLab:
    """
    AEGIS AI - ADVANCED MEMORY MANAGEMENT LAB

    Physical RAM
    L1 / L2 / L3 Cache
    Cache Replacement (LRU)
    Cache Latency Simulation
    Virtual Memory
    Paging
    Page Fault
    Page Table
    TLB
    Memory Statistics
    Memory History
    """

    def __init__(
        self,
        ram_size=2 * 1024 * 1024,
        page_size=4096,
        cache_line_size=64,
        l1_capacity=64,
        l2_capacity=256,
        l3_capacity=1024
    ):
        self.ram_size = int(ram_size)
        self.page_size = int(page_size)
        self.cache_line_size = int(cache_line_size)

        capacities = {
            "L1": int(l1_capacity),
            "L2": int(l2_capacity),
            "L3": int(l3_capacity)
        }

        if min(
            self.ram_size,
            self.page_size,
            self.cache_line_size,
            *capacities.values()
        ) <= 0:
            raise ValueError(
                "Bellek ve cache boyutlarÄ± pozitif olmalÄ±dÄ±r."
            )

        if self.page_size > self.ram_size:
            raise ValueError(
                "Sayfa boyutu RAM boyutunu aÅŸamaz."
            )

        self.ram = bytearray(self.ram_size)
        self.lock = RLock()

        self.cache = {
            "L1": OrderedDict(),
            "L2": OrderedDict(),
            "L3": OrderedDict()
        }

        self.cache_capacity = capacities

        self.cache_stats = {
            level: {
                "hits": 0,
                "misses": 0,
                "evictions": 0
            }
            for level in self.cache
        }

        # BasitleÅŸtirilmiÅŸ eÄŸitim amaÃ§lÄ± eriÅŸim gecikmeleri.
        self.cache_latency = {
            "L1": 1,
            "L2": 4,
            "L3": 12,
            "RAM": 50
        }

        self.total_latency = 0
        self.last_access_level = None

        self.page_table = {}
        self.tlb = OrderedDict()
        self.tlb_capacity = 64

        self.next_frame = 0
        self.virtual_page_count = 0

        self.page_faults = 0
        self.page_hits = 0
        self.tlb_hits = 0
        self.tlb_misses = 0

        self.read_count = 0
        self.write_count = 0

        self.history = []
        self.history_limit = 10000

    # ==================================================
    # ADDRESS VALIDATION
    # ==================================================

    def _validate(self, address, size=1):
        address = int(address)
        size = int(size)

        if address < 0 or size <= 0:
            raise ValueError(
                "GeÃ§ersiz bellek adresi veya boyutu."
            )

        if address + size > self.ram_size:
            raise MemoryError(
                "RAM sÄ±nÄ±rlarÄ± aÅŸÄ±ldÄ±."
            )

        return address, size

    # ==================================================
    # HISTORY
    # ==================================================

    def _record(
        self,
        operation,
        address=None,
        size=None,
        details=None
    ):
        entry = {
            "timestamp": datetime.now().isoformat(),
            "operation": str(operation),
            "address": address,
            "size": size,
            "details": details or {}
        }

        self.history.append(entry)

        if len(self.history) > self.history_limit:
            del self.history[
                :len(self.history) - self.history_limit
            ]

    # ==================================================
    # CACHE INTERNALS
    # ==================================================

    def _cache_insert(self, level, line):
        cache = self.cache[level]

        if line in cache:
            cache.move_to_end(line)
            return

        cache[line] = True
        cache.move_to_end(line)

        while len(cache) > self.cache_capacity[level]:
            cache.popitem(last=False)
            self.cache_stats[level]["evictions"] += 1

    def _cache_access(self, address):
        line = address // self.cache_line_size

        # L1 -> L2 -> L3 -> RAM
        for level in ("L1", "L2", "L3"):
            cache = self.cache[level]

            if line in cache:
                cache.move_to_end(line)
                self.cache_stats[level]["hits"] += 1

                # Inclusive cache promotion.
                if level == "L2":
                    self._cache_insert("L1", line)

                elif level == "L3":
                    self._cache_insert("L2", line)
                    self._cache_insert("L1", line)

                latency = self.cache_latency[level]
                self.total_latency += latency
                self.last_access_level = level

                return {
                    "level": level,
                    "latency": latency,
                    "line": line
                }

            self.cache_stats[level]["misses"] += 1

        # TÃ¼m cache seviyeleri miss:
        # Veri RAM'den alÄ±nÄ±r ve cache seviyelerine yerleÅŸtirilir.
        self._cache_insert("L3", line)
        self._cache_insert("L2", line)
        self._cache_insert("L1", line)

        latency = self.cache_latency["RAM"]
        self.total_latency += latency
        self.last_access_level = "RAM"

        return {
            "level": "RAM",
            "latency": latency,
            "line": line
        }

    def flush_cache(self):
        with self.lock:
            for cache in self.cache.values():
                cache.clear()

            self._record("CACHE_FLUSH")

        return True

    # ==================================================
    # PHYSICAL RAM
    # ==================================================

    def read(self, address, size=8):
        with self.lock:
            address, size = self._validate(
                address,
                size
            )

            access = self._cache_access(address)

            data = bytes(
                self.ram[address:address + size]
            )

            self.read_count += 1

            self._record(
                "READ",
                address,
                size,
                {
                    "cache_level": access["level"],
                    "latency": access["latency"]
                }
            )

            return data

    def write(self, address, value, size=8):
        with self.lock:
            if isinstance(value, bytes):
                data = value
                size = len(data)

            elif isinstance(value, bytearray):
                data = bytes(value)
                size = len(data)

            else:
                size = int(size)
                number = int(value)

                if number < 0:
                    raise ValueError(
                        "Unsigned bellek yazÄ±mÄ±nda negatif deÄŸer kullanÄ±lamaz."
                    )

                data = number.to_bytes(
                    size,
                    byteorder="little",
                    signed=False
                )

            address, size = self._validate(
                address,
                size
            )

            access = self._cache_access(address)

            self.ram[address:address + size] = data

            self.write_count += 1

            self._record(
                "WRITE",
                address,
                size,
                {
                    "cache_level": access["level"],
                    "latency": access["latency"]
                }
            )

            return True

    def read_int(self, address, size=8):
        return int.from_bytes(
            self.read(address, size),
            byteorder="little"
        )

    def write_int(self, address, value, size=8):
        return self.write(
            address,
            value,
            size
        )
    # ==================================================
    # VIRTUAL MEMORY
    # ==================================================

    def _allocate_page(self, virtual_page):
        max_frames = self.ram_size // self.page_size

        if self.next_frame >= max_frames:
            raise MemoryError(
                "Fiziksel RAM'de boÅŸ frame kalmadÄ±."
            )

        physical_frame = self.next_frame
        self.next_frame += 1

        self.page_table[virtual_page] = physical_frame
        self.virtual_page_count += 1

        self._record(
            "PAGE_ALLOCATED",
            details={
                "virtual_page": virtual_page,
                "physical_frame": physical_frame
            }
        )

        return physical_frame

    def translate(self, virtual_address):
        with self.lock:
            virtual_address = int(virtual_address)

            if virtual_address < 0:
                raise ValueError(
                    "Sanal adres negatif olamaz."
                )

            virtual_page = (
                virtual_address // self.page_size
            )

            offset = (
                virtual_address % self.page_size
            )

            if virtual_page in self.tlb:
                physical_frame = self.tlb[
                    virtual_page
                ]

                self.tlb.move_to_end(virtual_page)
                self.page_hits += 1
                self.tlb_hits += 1

                tlb_status = "HIT"

            elif virtual_page in self.page_table:
                physical_frame = self.page_table[
                    virtual_page
                ]

                self.page_hits += 1
                self.tlb_misses += 1

                self._update_tlb(
                    virtual_page,
                    physical_frame
                )

                tlb_status = "MISS"

            else:
                self.page_faults += 1
                self.tlb_misses += 1

                physical_frame = self._allocate_page(
                    virtual_page
                )

                self._update_tlb(
                    virtual_page,
                    physical_frame
                )

                tlb_status = "PAGE_FAULT"

            physical_address = (
                physical_frame * self.page_size + offset
            )

            if physical_address >= self.ram_size:
                raise MemoryError(
                    "Ã‡evrilen fiziksel adres RAM sÄ±nÄ±rÄ±nÄ± aÅŸÄ±yor."
                )

            result = {
                "virtual_address": virtual_address,
                "virtual_page": virtual_page,
                "physical_frame": physical_frame,
                "offset": offset,
                "physical_address": physical_address,
                "tlb_status": tlb_status
            }

            self._record(
                "ADDRESS_TRANSLATION",
                physical_address,
                details=result
            )

            return result

    def _update_tlb(self, virtual_page, frame):
        self.tlb[virtual_page] = frame
        self.tlb.move_to_end(virtual_page)

        while len(self.tlb) > self.tlb_capacity:
            self.tlb.popitem(last=False)

    def virtual_read(self, virtual_address, size=8):
        with self.lock:
            translation = self.translate(
                virtual_address
            )

            physical_address = translation[
                "physical_address"
            ]

            # Sayfa sÄ±nÄ±rÄ±nÄ±n aÅŸÄ±lmasÄ±nÄ± engelle.
            offset = translation["offset"]

            if offset + int(size) > self.page_size:
                raise MemoryError(
                    "Sanal okuma sayfa sÄ±nÄ±rÄ±nÄ± aÅŸÄ±yor."
                )

            data = self.read(
                physical_address,
                size
            )

            return {
                "translation": translation,
                "data": data
            }

    def virtual_write(
        self,
        virtual_address,
        value,
        size=8
    ):
        with self.lock:
            translation = self.translate(
                virtual_address
            )

            physical_address = translation[
                "physical_address"
            ]

            actual_size = (
                len(value)
                if isinstance(value, (bytes, bytearray))
                else int(size)
            )

            if (
                translation["offset"] + actual_size
                > self.page_size
            ):
                raise MemoryError(
                    "Sanal yazma sayfa sÄ±nÄ±rÄ±nÄ± aÅŸÄ±yor."
                )

            self.write(
                physical_address,
                value,
                size
            )

            return {
                "success": True,
                "translation": translation
            }

    # ==================================================
    # PAGE TABLE AND TLB
    # ==================================================

    def get_page_table(self):
        with self.lock:
            return dict(self.page_table)

    def clear_tlb(self):
        with self.lock:
            self.tlb.clear()

            self._record("TLB_FLUSH")

        return True

    # ==================================================
    # MEMORY MAP
    # ==================================================

    def memory_map(self):
        with self.lock:
            return {
                "ram": {
                    "start": 0,
                    "end": self.ram_size,
                    "size": self.ram_size
                },
                "page_size": self.page_size,
                "physical_frames": (
                    self.ram_size // self.page_size
                ),
                "allocated_frames": self.next_frame,
                "free_frames": (
                    self.ram_size // self.page_size
                    - self.next_frame
                )
            }

    # ==================================================
    # CACHE STATISTICS
    # ==================================================

    def cache_statistics(self):
        with self.lock:
            result = {}

            for level, stats in self.cache_stats.items():
                total = (
                    stats["hits"] + stats["misses"]
                )

                hit_rate = (
                    stats["hits"] / total * 100
                    if total else 0
                )

                result[level] = {
                    **stats,
                    "entries": len(self.cache[level]),
                    "capacity": self.cache_capacity[level],
                    "hit_rate": round(hit_rate, 2)
                }

            return result

            # ==================================================
            # COMPLETE STATISTICS
            # ==================================================

    def statistics(self):
        with self.lock:
            cache_results = self.cache_statistics()

            total_cache_accesses = sum(
                stats["hits"] + stats["misses"]
                for stats in self.cache_stats.values()
            )

            total_cache_hits = sum(
                stats["hits"]
                for stats in self.cache_stats.values()
            )

            total_cache_misses = sum(
                stats["misses"]
                for stats in self.cache_stats.values()
            )

            return {
                "unit": "AEGIS MEMORY LAB",

                "ram_size": self.ram_size,
                "ram_used": self.next_frame * self.page_size,
                "ram_free": (
                        self.ram_size
                        - self.next_frame * self.page_size
                ),

                "page_size": self.page_size,
                "cache_line_size": self.cache_line_size,

                "read_count": self.read_count,
                "write_count": self.write_count,

                "cache": cache_results,
                "cache_accesses": total_cache_accesses,
                "cache_hits": total_cache_hits,
                "cache_misses": total_cache_misses,

                "cache_hit_rate": round(
                    total_cache_hits / total_cache_accesses * 100,
                    2
                ) if total_cache_accesses else 0,

                "cache_miss_rate": round(
                    total_cache_misses / total_cache_accesses * 100,
                    2
                ) if total_cache_accesses else 0,

                "average_latency": round(
                    self.total_latency / total_cache_accesses,
                    2
                ) if total_cache_accesses else 0,

                "last_access_level": self.last_access_level,

                "page_faults": self.page_faults,
                "page_hits": self.page_hits,
                "tlb_hits": self.tlb_hits,
                "tlb_misses": self.tlb_misses,

                "mapped_virtual_pages": len(self.page_table),
                "tlb_entries": len(self.tlb),

                "history_entries": len(self.history)
            }

    def get_history(self):
        with self.lock:
            return [
                dict(item)
                for item in self.history
            ]

    def reset_statistics(self):
        with self.lock:
            for stats in self.cache_stats.values():
                stats["hits"] = 0
                stats["misses"] = 0
                stats["evictions"] = 0

            self.read_count = 0
            self.write_count = 0

            self.page_faults = 0
            self.page_hits = 0
            self.tlb_hits = 0
            self.tlb_misses = 0

            self.total_latency = 0
            self.last_access_level = None

            self._record("STATISTICS_RESET")

        return True

# ======================================================
# SELF TEST
# ======================================================

if __name__ == "__main__":
    memory = MemoryLab()

    print("\n--- PHYSICAL MEMORY TEST ---")

    memory.write_int(100, 12345, size=8)

    print(
        "RAM READ:",
        memory.read_int(100, size=8)
    )

    print("\n--- CACHE TEST ---")

    memory.read_int(100)
    memory.read_int(100)
    memory.read_int(100)

    print(memory.cache_statistics())

    print("\n--- VIRTUAL MEMORY TEST ---")

    print(
        memory.virtual_write(
            0x1000,
            555,
            size=8
        )
    )

    print(
        memory.virtual_read(
            0x1000,
            size=8
        )
    )

    print("\n--- PAGE TABLE ---")
    print(memory.get_page_table())

    print("\n--- MEMORY MAP ---")
    print(memory.memory_map())

    print("\n--- STATISTICS ---")
    print(memory.statistics())
