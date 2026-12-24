
import ctypes
import os
import threading


# ============================================================
# AEGIS AI - CISC x86-64 ASSEMBLY BRIDGE
# Python <-> NASM DLL
# ============================================================

BASE_DIR = os.path.dirname(
    os.path.dirname(os.path.abspath(__file__))
)

DLL_PATH = os.path.join(BASE_DIR, "build", "assembly", "aegis_asm.dll")

UINT64_MAX = (1 << 64) - 1

_LOCK = threading.RLock()

_dll = None
_functions = {}
_load_error = None


# ============================================================
# INPUT VALIDATION
# ============================================================

def _to_uint64(value, name="value"):

    try:
        number = int(value)
    except (TypeError, ValueError, OverflowError):
        raise ValueError(f"{name} must be an integer.")

    if number < 0 or number > UINT64_MAX:
        raise ValueError(
            f"{name} must be between 0 and {UINT64_MAX}."
        )

    return number


def _to_binary(value, name="indicator"):

    number = _to_uint64(value, name)

    if number not in (0, 1):
        raise ValueError(f"{name} must be 0 or 1.")

    return number


# ============================================================
# DLL LOADING
# ============================================================

def _load_engine():

    global _dll
    global _functions
    global _load_error

    with _LOCK:

        if _dll is not None:
            return True

        if not os.path.isfile(DLL_PATH):

            _load_error = (
                f"Assembly DLL not found: {DLL_PATH}"
            )

            return False

        try:

            library = ctypes.CDLL(DLL_PATH)

            specifications = {

                "calculate_risk": (
                    ctypes.c_uint32,
                    [
                        ctypes.c_uint64,
                        ctypes.c_uint64,
                        ctypes.c_uint64,
                        ctypes.c_uint64,
                    ],
                ),

                "get_feature_mask": (
                    ctypes.c_uint32,
                    [
                        ctypes.c_uint64,
                        ctypes.c_uint64,
                        ctypes.c_uint64,
                        ctypes.c_uint64,
                    ],
                ),

                "control_decision": (
                    ctypes.c_uint32,
                    [ctypes.c_uint32],
                ),

                "analyze_packet": (
                    ctypes.c_uint32,
                    [
                        ctypes.c_uint64,
                        ctypes.c_uint64,
                        ctypes.c_uint64,
                        ctypes.c_uint64,
                    ],
                ),

                "analyze_visual": (
                    ctypes.c_uint32,
                    [
                        ctypes.c_uint64,
                        ctypes.c_uint64,
                        ctypes.c_uint64,
                        ctypes.c_uint64,
                    ],
                ),

                "logical_alu": (
                    ctypes.c_uint64,
                    [
                        ctypes.c_uint64,
                        ctypes.c_uint64,
                        ctypes.c_uint64,
                    ],
                ),
                "aegis_half_adder": (
                    ctypes.c_uint32,
                    [ctypes.c_uint64, ctypes.c_uint64],
                ),

                "aegis_full_adder": (
                    ctypes.c_uint32,
                    [ctypes.c_uint64, ctypes.c_uint64, ctypes.c_uint64],
                ),
                "aegis_packet_features": (
                    ctypes.c_uint32,
                    [
                        ctypes.c_uint64,
                        ctypes.c_uint64,
                        ctypes.c_uint64,
                        ctypes.c_uint64,
                        ctypes.c_uint64,
                    ],
                ),
                "aegis_intelligence_risk": (
                    ctypes.c_uint32,
                    [
                        ctypes.c_uint64,
                        ctypes.c_uint64,
                        ctypes.c_uint64,
                        ctypes.c_uint64,
                        ctypes.c_uint64,
                    ],
                ),
            }

            loaded = {}

            for name, specification in specifications.items():

                restype, argtypes = specification

                try:
                    function = getattr(library, name)
                except AttributeError:
                    continue

                function.restype = restype
                function.argtypes = argtypes

                loaded[name] = function

            required = (
                "calculate_risk",
                "get_feature_mask",
                "control_decision",
                "analyze_packet",
                "analyze_visual",
                "logical_alu",
                "aegis_packet_features",
                "aegis_intelligence_risk",
            )

            missing = [
                name for name in required
                if name not in loaded
            ]

            if missing:

                _load_error = (
                    "Missing Assembly exports: "
                    + ", ".join(missing)
                )

                return False

            _dll = library
            _functions = loaded
            _load_error = None

            return True

        except Exception as error:

            _load_error = str(error)
            _dll = None
            _functions = {}

            return False


def is_assembly_available():
    return _load_engine()


def get_engine_status():

    available = _load_engine()

    return {
        "available": available,
        "engine": "NASM CISC x86-64 Assembly",
        "dll_path": DLL_PATH,
        "dll_exists": os.path.isfile(DLL_PATH),
        "loaded_functions": list(_functions.keys()),
        "error": _load_error,
    }


# ============================================================
# ASSEMBLY FUNCTION ACCESS
# ============================================================

def _call(name, *args):

    if not _load_engine():
        raise RuntimeError(
            _load_error or "Assembly engine unavailable."
        )

    function = _functions.get(name)

    if function is None:
        raise RuntimeError(
            f"Assembly function not loaded: {name}"
        )

    with _LOCK:
        return int(function(*args))


# ============================================================
# LOW LEVEL ASSEMBLY FUNCTIONS
# ============================================================

def calculate_assembly_risk(
    packet_size,
    packet_rate,
    failed_connections,
    unusual_port,
):

    values = [
        _to_uint64(packet_size, "packet_size"),
        _to_uint64(packet_rate, "packet_rate"),
        _to_uint64(failed_connections, "failed_connections"),
        _to_uint64(unusual_port, "unusual_port"),
    ]

    return _call("calculate_risk", *values)


def get_assembly_feature_mask(
    packet_size,
    packet_rate,
    failed_connections,
    unusual_port,
):

    values = [
        _to_uint64(packet_size, "packet_size"),
        _to_uint64(packet_rate, "packet_rate"),
        _to_uint64(failed_connections, "failed_connections"),
        _to_uint64(unusual_port, "unusual_port"),
    ]

    return _call("get_feature_mask", *values)


def get_assembly_control_decision(feature_mask):

    mask = _to_uint64(feature_mask, "feature_mask")

    if mask > 15:
        raise ValueError(
            "Feature mask must be between 0 and 15."
        )

    return _call("control_decision", mask)


def run_logical_alu(a, b, operation):

    a = _to_uint64(a, "A")
    b = _to_uint64(b, "B")
    operation = _to_uint64(operation, "operation")

    if operation not in (0, 1, 2, 3):
        raise ValueError(
            "Operation must be 0=AND, 1=OR, 2=XOR, 3=NOT A."
        )

    return _call("logical_alu", a, b, operation)


def run_half_adder(a, b):
    a = _to_uint64(a, "A")
    b = _to_uint64(b, "B")

    if a not in (0, 1) or b not in (0, 1):
        raise ValueError("Half Adder inputs must be 0 or 1.")

    packed = _call("aegis_half_adder", a, b)
    return {
        "sum": packed & 1,
        "carry": (packed >> 1) & 1,
    }


def run_full_adder(a, b, carry_in):
    a = _to_uint64(a, "A")
    b = _to_uint64(b, "B")
    carry_in = _to_uint64(carry_in, "carry_in")

    if any(value not in (0, 1) for value in (a, b, carry_in)):
        raise ValueError("Full Adder inputs must be 0 or 1.")

    packed = _call("aegis_full_adder", a, b, carry_in)
    return {
        "sum": packed & 1,
        "carry": (packed >> 1) & 1,
    }


# ============================================================
def run_intelligence_risk(
    unusual_protocol,
    sensitive_port,
    large_packet,
    port_scan,
    high_traffic,
):
    values = [
        _to_uint64(unusual_protocol, "unusual_protocol"),
        _to_uint64(sensitive_port, "sensitive_port"),
        _to_uint64(large_packet, "large_packet"),
        _to_uint64(port_scan, "port_scan"),
        _to_uint64(high_traffic, "high_traffic"),
    ]

    return _call("aegis_intelligence_risk", *values)

def run_packet_feature_flags(
    packet_size,
    packet_rate,
    failed_connections,
    destination_port,
    has_destination_port,
):
    values = [
        _to_uint64(packet_size, "packet_size"),
        _to_uint64(packet_rate, "packet_rate"),
        _to_uint64(failed_connections, "failed_connections"),
        _to_uint64(destination_port, "destination_port"),
        _to_uint64(has_destination_port, "has_destination_port"),
    ]
    return _call("aegis_packet_features", *values)

# REGISTER SNAPSHOT
# ============================================================

def _build_register_snapshot(
    input_registers,
    output_registers,
):

    registers = {}

    registers.update(input_registers)
    registers.update(output_registers)

    return registers


# ============================================================
# NETWORK ASSEMBLY PIPELINE
# ============================================================

def run_assembly_pipeline(
    packet_size,
    packet_rate,
    failed_connections,
    unusual_port,
):

    values = {
        "packet_size": _to_uint64(
            packet_size, "packet_size"
        ),
        "packet_rate": _to_uint64(
            packet_rate, "packet_rate"
        ),
        "failed_connections": _to_uint64(
            failed_connections, "failed_connections"
        ),
        "unusual_port": _to_uint64(
            unusual_port, "unusual_port"
        ),
    }

    if not _load_engine():

        return {
            "available": False,
            "executed": False,
            "engine": "ASSEMBLY UNAVAILABLE",
            "error": _load_error,
            "feature_mask": None,
            "decision": -1,
            "risk_score": None,
            "risk_source": "UNAVAILABLE",
            "registers": {},
            "input_registers": {},
            "output_registers": {},
        }

    try:

        args = (
            values["packet_size"],
            values["packet_rate"],
            values["failed_connections"],
            values["unusual_port"],
        )

        # Actual NASM Assembly execution.
        packed_result = _call(
            "analyze_packet",
            *args
        )

        feature_mask = packed_result & 0x0F
        decision = (packed_result >> 4) & 0x03

        # Independent Assembly verification.
        direct_mask = _call(
            "get_feature_mask",
            *args
        )

        direct_decision = _call(
            "control_decision",
            direct_mask
        )

        risk_score = _call(
            "calculate_risk",
            *args
        )

        if feature_mask != direct_mask:
            raise RuntimeError(
                "Assembly feature-mask verification failed."
            )

        if decision != direct_decision:
            raise RuntimeError(
                "Assembly control-decision verification failed."
            )

        if feature_mask > 15:
            raise RuntimeError(
                "Invalid Assembly feature mask."
            )

        if decision not in (0, 1, 2):
            raise RuntimeError(
                "Invalid Assembly control decision."
            )

        if not 0 <= risk_score <= 100:
            raise RuntimeError(
                "Invalid Assembly risk score."
            )

        decision_names = {
            0: "NORMAL",
            1: "WARNING",
            2: "CRITICAL",
        }

        input_registers = {
            "RCX": values["packet_size"],
            "RDX": values["packet_rate"],
            "R8": values["failed_connections"],
            "R9": values["unusual_port"],
        }

        output_registers = {
            "RAX": packed_result,
            "R10": feature_mask,
        }

        registers = _build_register_snapshot(
            input_registers,
            output_registers
        )

        return {

            "available": True,
            "executed": True,

            "engine": "NASM CISC x86-64 Assembly",

            "feature_mask": feature_mask,
            "decision": decision,
            "decision_name": decision_names[decision],

            "risk_score": risk_score,
            "risk_source": "ASSEMBLY",

            "packed_result": packed_result,

            "input_registers": input_registers,
            "output_registers": output_registers,

            # Unified register snapshot for terminal.
            "registers": registers,

            "feature_bits": {
                "large_packet": bool(feature_mask & 1),
                "high_packet_rate": bool(feature_mask & 2),
                "failed_connections": bool(feature_mask & 4),
                "unusual_port": bool(feature_mask & 8),
            },

            "verification": {
                "packed_mask_matches": (
                    feature_mask == direct_mask
                ),
                "packed_decision_matches": (
                    decision == direct_decision
                ),
            },

            "error": None,
        }

    except Exception as error:

        return {
            "available": False,
            "executed": False,
            "engine": "ASSEMBLY EXECUTION ERROR",
            "error": str(error),
            "feature_mask": None,
            "decision": -1,
            "risk_score": None,
            "risk_source": "UNAVAILABLE",
            "registers": {},
            "input_registers": {},
            "output_registers": {},
        }


# ============================================================
# VISUAL ASSEMBLY PIPELINE
# ============================================================

def run_visual_assembly(
    phishing_indicator,
    suspicious_url_indicator,
    qr_risk_indicator,
    metadata_risk_indicator,
):

    indicators = {
        "phishing_indicator": _to_binary(
            phishing_indicator,
            "phishing_indicator"
        ),
        "suspicious_url_indicator": _to_binary(
            suspicious_url_indicator,
            "suspicious_url_indicator"
        ),
        "qr_risk_indicator": _to_binary(
            qr_risk_indicator,
            "qr_risk_indicator"
        ),
        "metadata_risk_indicator": _to_binary(
            metadata_risk_indicator,
            "metadata_risk_indicator"
        ),
    }

    if not _load_engine():

        return {
            "available": False,
            "executed": False,
            "engine": "ASSEMBLY UNAVAILABLE",
            "error": _load_error,
            "feature_mask": None,
            "decision": -1,
            "registers": {},
        }

    try:

        args = (
            indicators["phishing_indicator"],
            indicators["suspicious_url_indicator"],
            indicators["qr_risk_indicator"],
            indicators["metadata_risk_indicator"],
        )

        packed_result = _call(
            "analyze_visual",
            *args
        )

        feature_mask = packed_result & 0x0F
        decision = (packed_result >> 4) & 0x03

        if feature_mask > 15:
            raise RuntimeError(
                "Invalid visual Assembly feature mask."
            )

        if decision not in (0, 1, 2):
            raise RuntimeError(
                "Invalid visual Assembly decision."
            )

        decision_names = {
            0: "NORMAL",
            1: "WARNING",
            2: "CRITICAL",
        }

        input_registers = {
            "RCX": args[0],
            "RDX": args[1],
            "R8": args[2],
            "R9": args[3],
        }

        output_registers = {
            "RAX": packed_result,
            "R10": feature_mask,
        }

        registers = _build_register_snapshot(
            input_registers,
            output_registers
        )

        return {

            "available": True,
            "executed": True,

            "engine": "NASM CISC x86-64 Assembly",

            "feature_mask": feature_mask,
            "decision": decision,
            "decision_name": decision_names[decision],

            "packed_result": packed_result,

            "input_registers": input_registers,
            "output_registers": output_registers,
            "registers": registers,

            "visual_bits": {
                "phishing": bool(feature_mask & 1),
                "suspicious_url": bool(feature_mask & 2),
                "suspicious_qr": bool(feature_mask & 4),
                "metadata_risk": bool(feature_mask & 8),
            },

            "indicators": indicators,
            "error": None,
        }

    except Exception as error:

        return {
            "available": False,
            "executed": False,
            "engine": "ASSEMBLY EXECUTION ERROR",
            "error": str(error),
            "feature_mask": None,
            "decision": -1,
            "registers": {},
        }


# ============================================================
# COMPATIBILITY ALIASES
# ============================================================

def get_assembly_risk(
    packet_size,
    packet_rate,
    failed_connections,
    unusual_port,
):

    return calculate_assembly_risk(
        packet_size,
        packet_rate,
        failed_connections,
        unusual_port,
    )


def get_feature_mask(
    packet_size,
    packet_rate,
    failed_connections,
    unusual_port,
):

    return get_assembly_feature_mask(
        packet_size,
        packet_rate,
        failed_connections,
        unusual_port,
    )


def control_decision(feature_mask):

    return get_assembly_control_decision(
        feature_mask
    )


# ============================================================
# DIRECT MODULE TEST
# Run with: python -m ai_engine.assembly_bridge
# ============================================================

if __name__ == "__main__":

    print("=" * 65)
    print("AEGIS AI - ASSEMBLY BRIDGE DIAGNOSTICS")
    print("=" * 65)

    status = get_engine_status()

    print("\n[ENGINE STATUS]")
    print("Available:", status["available"])
    print("DLL:", status["dll_path"])
    print("Functions:", status["loaded_functions"])

    if not status["available"]:
        print("ERROR:", status["error"])
        raise SystemExit(1)

    test_cases = [
        (0, 0, 0, 0),
        (1500, 100, 0, 0),
        (500, 1200, 0, 0),
        (500, 100, 15, 0),
        (1500, 1200, 15, 1),
    ]

    print("\n[NETWORK ASSEMBLY TESTS]")

    for packet in test_cases:

        result = run_assembly_pipeline(*packet)

        print("\nInput:", packet)
        print("Available:", result["available"])
        print("Executed:", result["executed"])
        print("Feature Mask:", result["feature_mask"])

        print(
            "Decision:",
            result.get("decision_name", result["error"])
        )

        print("Risk:", result["risk_score"])
        print("Registers:", result["registers"])
        print("Verification:", result.get("verification"))

        if not result["available"]:
            raise SystemExit(1)

    print("\n[VISUAL ASSEMBLY TEST]")

    visual = run_visual_assembly(1, 1, 0, 1)

    print(visual)

    if not visual["available"]:
        raise SystemExit(1)

    print("\n[LOGICAL ALU TEST]")

    print("AND:", run_logical_alu(12, 10, 0))
    print("OR:", run_logical_alu(12, 10, 1))
    print("XOR:", run_logical_alu(12, 10, 2))
    print("NOT:", run_logical_alu(12, 0, 3))

    print("\nASSEMBLY BRIDGE TESTS COMPLETED.")
