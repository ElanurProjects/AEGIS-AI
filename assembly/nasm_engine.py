
import ctypes
import json
import shutil
import subprocess
from pathlib import Path


BASE_DIR = Path(__file__).resolve().parent.parent
ASM_FILE = BASE_DIR / "assembly" / "engine.asm"
BUILD_DIR = BASE_DIR / "build" / "assembly"
OBJ_FILE = BUILD_DIR / "engine.obj"
DLL_FILE = BUILD_DIR / "aegis_asm.dll"


class NASMEngine:

    BINARY_OPERATIONS = {
        "add": "aegis_add",
        "sub": "aegis_sub",
        "mul": "aegis_mul",
        "div": "aegis_div",
        "mod": "aegis_mod",
        "and": "aegis_and",
        "or": "aegis_or",
        "xor": "aegis_xor",
        "shl": "aegis_shl",
        "shr": "aegis_shr",
        "cmp_flags": "aegis_cmp_flags",
        "test_flags": "aegis_test_flags",
        "stack_add": "aegis_stack_add",
    }

    UNARY_OPERATIONS = {
        "not": "aegis_not",
        "neg": "aegis_neg",
        "inc": "aegis_inc",
        "dec": "aegis_dec",
    }

    def __init__(self, auto_build=True):
        self.nasm = shutil.which("nasm")
        self.gcc = shutil.which("gcc")
        self.dll = None
        self.available = False
        self.last_error = None

        if auto_build:
            self.build()

        if DLL_FILE.exists():
            self._load()

    @staticmethod
    def tool_status():
        return {
            "nasm": shutil.which("nasm"),
            "gcc": shutil.which("gcc"),
            "assembly_file": ASM_FILE.exists(),
            "dll_file": DLL_FILE.exists(),
        }

    def build(self):
        self.nasm = shutil.which("nasm")
        self.gcc = shutil.which("gcc")

        if not self.nasm:
            self.last_error = "NASM bulunamadı."
            return False

        if not self.gcc:
            self.last_error = "GCC bulunamadı."
            return False

        if not ASM_FILE.exists():
            self.last_error = f"Assembly dosyası bulunamadı: {ASM_FILE}"
            return False

        BUILD_DIR.mkdir(parents=True, exist_ok=True)

        assemble = [
            self.nasm,
            "-f", "win64",
            str(ASM_FILE),
            "-o", str(OBJ_FILE),
        ]

        result = subprocess.run(
            assemble,
            capture_output=True,
            text=True
        )

        if result.returncode != 0:
            self.last_error = result.stderr
            return False

        link = [
            self.gcc,
            "-shared",
            "-o", str(DLL_FILE),
            str(OBJ_FILE),
        ]

        result = subprocess.run(
            link,
            capture_output=True,
            text=True
        )

        if result.returncode != 0:
            self.last_error = result.stderr
            return False

        self.last_error = None
        return True

    def _load(self):
        try:
            self.dll = ctypes.CDLL(str(DLL_FILE))
            self._register_functions()
            self.available = True
            self.last_error = None
            return True

        except (OSError, AttributeError) as exc:
            self.dll = None
            self.available = False
            self.last_error = str(exc)
            return False

    def _register_functions(self):
        u64 = ctypes.c_uint64
        u32 = ctypes.c_uint32

        for function_name in self.BINARY_OPERATIONS.values():
            function = getattr(self.dll, function_name)
            function.argtypes = [u64, u64]
            function.restype = u32 if function_name in (
                "aegis_cmp_flags",
                "aegis_test_flags"
            ) else u64

        for function_name in self.UNARY_OPERATIONS.values():
            function = getattr(self.dll, function_name)
            function.argtypes = [u64]
            function.restype = u64

    def _require_engine(self):
        if not self.available or self.dll is None:
            raise RuntimeError(
                f"NASM motoru kullanılamıyor: {self.last_error}"
            )

    @staticmethod
    def _to_u64(value):
        return int(value) & 0xFFFFFFFFFFFFFFFF

    def execute(self, operation, a, b=None):
        self._require_engine()

        operation = operation.lower()
        a = self._to_u64(a)

        if operation in self.UNARY_OPERATIONS:
            function = getattr(
                self.dll,
                self.UNARY_OPERATIONS[operation]
            )
            return int(function(a))

        if operation not in self.BINARY_OPERATIONS:
            raise ValueError(f"Bilinmeyen NASM işlemi: {operation}")

        if b is None:
            raise ValueError(f"{operation} işlemi ikinci operand gerektirir.")

        b = self._to_u64(b)

        function = getattr(
            self.dll,
            self.BINARY_OPERATIONS[operation]
        )

        result = int(function(a, b))

        if operation == "cmp_flags":
            return {
                "CF": result & 1,
                "ZF": (result >> 1) & 1,
                "SF": (result >> 2) & 1,
                "OF": (result >> 3) & 1,
            }

        if operation == "test_flags":
            return {
                "ZF": result & 1,
                "SF": (result >> 1) & 1,
                "PF": (result >> 2) & 1,
            }

        return result

    def compare_flags(self, a, b):
        return self.execute("cmp_flags", a, b)

    def test_flags(self, a, b):
        return self.execute("test_flags", a, b)

    def divide(self, a, b):
        if int(b) == 0:
            raise ZeroDivisionError("Sıfıra bölme yapılamaz.")
        return self.execute("div", a, b)

    def modulo(self, a, b):
        if int(b) == 0:
            raise ZeroDivisionError("Sıfıra bölme yapılamaz.")
        return self.execute("mod", a, b)

    def negate(self, value):
        return self.execute("neg", value)

    def self_test(self):
        tests = []

        if not self.available:
            return {
                "success": False,
                "error": self.last_error,
                "tests": tests,
            }

        cases = [
            ("add", 10, 5, 15),
            ("sub", 10, 5, 5),
            ("mul", 10, 5, 50),
            ("div", 20, 5, 4),
            ("mod", 20, 6, 2),
            ("and", 12, 10, 8),
            ("or", 12, 10, 14),
            ("xor", 12, 10, 6),
            ("not", 0, None, 0xFFFFFFFFFFFFFFFF),
            ("neg", 5, None, 0xFFFFFFFFFFFFFFFB),
            ("inc", 5, None, 6),
            ("dec", 5, None, 4),
            ("shl", 3, 2, 12),
            ("shr", 12, 2, 3),
            ("stack_add", 10, 5, 15),
        ]

        for operation, a, b, expected in cases:
            try:
                actual = self.execute(operation, a, b)
                passed = actual == expected

                tests.append({
                    "operation": operation,
                    "expected": expected,
                    "actual": actual,
                    "passed": passed,
                })

            except Exception as exc:
                tests.append({
                    "operation": operation,
                    "passed": False,
                    "error": str(exc),
                })

        flags = self.compare_flags(10, 10)
        tests.append({
            "operation": "cmp_flags",
            "expected_zf": 1,
            "actual_zf": flags["ZF"],
            "passed": flags["ZF"] == 1,
        })

        test_flags = self.test_flags(0, 255)
        tests.append({
            "operation": "test_flags",
            "expected_zf": 1,
            "actual_zf": test_flags["ZF"],
            "passed": test_flags["ZF"] == 1,
        })

        passed = sum(1 for item in tests if item["passed"])

        return {
            "success": passed == len(tests),
            "total_tests": len(tests),
            "passed": passed,
            "failed": len(tests) - passed,
            "tests": tests,
        }


if __name__ == "__main__":
    engine = NASMEngine()

    print("AEGIS NASM x86-64 ENGINE")
    print("=" * 45)
    print(json.dumps(
        engine.tool_status(),
        indent=4,
        ensure_ascii=False
    ))

    if not engine.available:
        print("ENGINE ERROR:", engine.last_error)
    else:
        print(json.dumps(
            engine.self_test(),
            indent=4,
            ensure_ascii=False
        ))
