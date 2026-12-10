import ctypes
import platform
from pathlib import Path

class ThreatOutput(ctypes.Structure):
    _fields_ = [
        ("decision", ctypes.c_uint32),
        ("probability_bp", ctypes.c_uint32),
        ("benign_log_score", ctypes.c_int64),
        ("malicious_log_score", ctypes.c_int64),
    ]

def analyze_native_threat(feature_mask):
    if feature_mask is None:
        return {
            "status": "FEATURE_MASK_REQUIRED",
            "message": "An 8-bit feature_mask is required by the NASM model."
        }

    try:
        mask = int(feature_mask)
    except (TypeError, ValueError):
        return {"status": "INVALID_FEATURE_MASK"}

    if mask < 0 or mask > 255:
        return {"status": "INVALID_FEATURE_MASK"}

    if platform.system() != "Linux":
        return {"status": "LINUX_RUNTIME_REQUIRED"}

    library_path = Path(__file__).resolve().parent / "native" / "libaegis_threat.so"

    if not library_path.is_file():
        return {"status": "NATIVE_LIBRARY_NOT_FOUND"}

    try:
        lib = ctypes.CDLL(str(library_path))
        function = lib.aegis_cloud_analyze_sysv
        function.argtypes = [
            ctypes.c_uint64,
            ctypes.POINTER(ThreatOutput)
        ]
        function.restype = ctypes.c_uint64

        output = ThreatOutput()
        returned_decision = function(mask, ctypes.byref(output))

        names = {0: "BENIGN", 1: "MALICIOUS", 2: "UNKNOWN"}
        decision = names.get(int(returned_decision), "UNKNOWN")

        return {
            "status": "EXECUTED",
            "engine": "AEGIS NASM x86-64 Statistical Threat Engine",
            "feature_mask": mask,
            "decision": decision,
            "malicious_probability_basis_points": (
                int(output.probability_bp) if decision != "UNKNOWN" else None
            ),
            "malicious_probability_percent": (
                round(int(output.probability_bp) / 100, 2)
                if decision != "UNKNOWN" else None
            ),
            "benign_log_score_q16_16": int(output.benign_log_score),
            "malicious_log_score_q16_16": int(output.malicious_log_score),
            "calibration": {
                "status": "NOT_INCLUDED_IN_ANALYSIS_API",
                "note": "Brier/ECE are not presented as calibrated results by this endpoint."
            }
        }
    except Exception as exc:
        return {
            "status": "NATIVE_EXECUTION_ERROR",
            "error": str(exc)[:300]
        }
