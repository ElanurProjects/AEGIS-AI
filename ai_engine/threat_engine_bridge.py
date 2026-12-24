import ctypes
import json
import os
import threading
from pathlib import Path


class ThreatAnalysisResult(ctypes.Structure):
    _fields_ = [
        ("decision", ctypes.c_uint32),
        ("malicious_probability", ctypes.c_uint32),
        ("benign_log_score", ctypes.c_int64),
        ("malicious_log_score", ctypes.c_int64),
    ]


class ThreatPolicyResult(ctypes.Structure):
    _fields_ = [
        ("severity", ctypes.c_uint32),
        ("recommendation", ctypes.c_uint32),
    ]


class ThreatEngineBridge:
    DECISIONS = {0: "BENIGN", 1: "MALICIOUS", 2: "UNKNOWN"}
    SEVERITIES = {0: "LOW", 1: "GUARDED", 2: "HIGH", 3: "CRITICAL"}
    RECOMMENDATIONS = {
        0: "NORMAL_MONITORING",
        1: "ENHANCED_MONITORING",
        2: "SECURITY_REVIEW",
        3: "ISOLATION_RECOMMENDED",
    }

    SOURCE_TYPES = {1, 2, 3, 4}
    SPLITS = {0, 1, 2}
    FEATURE_COUNT = 8
    _training_lock = threading.RLock()

    def __init__(self, dll_path=None):
        project_root = Path(__file__).resolve().parents[1]
        self._linux_abi = os.name != "nt"

        if self._linux_abi:
            native_dir = project_root / "cloud" / "native"
            dll_path = Path(dll_path) if dll_path else native_dir / "libaegis_threat_linux.so"
            self.mux_dll_path = native_dir / "libaegis_mux_linux.so"
            loader = ctypes.CDLL
        else:
            dll_path = Path(dll_path) if dll_path else (
                project_root / "assembly" / "threat_engine_integration" / "aegis_threat_engine.dll"
            )
            self.mux_dll_path = dll_path.parent / "aegis_mux.dll"
            loader = ctypes.WinDLL

        self.dll_path = Path(dll_path).resolve()
        self.mux_dll_path = self.mux_dll_path.resolve()
        if not self.dll_path.is_file():
            raise FileNotFoundError(str(self.dll_path))
        if not self.mux_dll_path.is_file():
            raise FileNotFoundError(str(self.mux_dll_path))

        self.dll = loader(str(self.dll_path))
        self.mux_dll = loader(str(self.mux_dll_path))
        self._mux_select = self.mux_dll.aegis_mux_select
        self._mux_select.argtypes = [
            ctypes.POINTER(ctypes.c_uint64),
            ctypes.c_uint64 if self._linux_abi else ctypes.c_uint32,
            ctypes.c_uint32,
            ctypes.POINTER(ctypes.c_uint32),
        ]
        self._mux_select.restype = ctypes.c_uint64

        self._ratio = getattr(self.dll, "aegis_probability_ratio_q32_sysv" if self._linux_abi else "aegis_probability_ratio_q32")
        self._ratio.argtypes = [ctypes.c_uint64, ctypes.c_uint64]
        self._ratio.restype = ctypes.c_int64

        self._log2 = getattr(self.dll, "aegis_fixed_log2_q32_sysv" if self._linux_abi else "aegis_fixed_log2_q32")
        self._log2.argtypes = [ctypes.c_uint64]
        self._log2.restype = ctypes.c_int64

        self._analyze = getattr(self.dll, "aegis_threat_analyze_sysv" if self._linux_abi else "aegis_threat_analyze")
        self._analyze.argtypes = [
            ctypes.c_uint64,
            ctypes.POINTER(ThreatAnalysisResult),
        ]
        self._analyze.restype = ctypes.c_uint32

        self._policy = getattr(self.dll, "aegis_probability_policy_sysv" if self._linux_abi else "aegis_probability_policy")
        self._policy.argtypes = [
            ctypes.c_uint32,
            ctypes.POINTER(ThreatPolicyResult),
        ]
        self._policy.restype = ctypes.c_int64

        self._total_count = ctypes.c_uint64.in_dll(
            self.dll, "aegis_training_sample_count"
        )
        self._benign_count = ctypes.c_uint64.in_dll(
            self.dll, "aegis_benign_sample_count"
        )
        self._malicious_count = ctypes.c_uint64.in_dll(
            self.dll, "aegis_malicious_sample_count"
        )

        self._benign_features = (
            ctypes.c_uint64 * self.FEATURE_COUNT
        ).in_dll(self.dll, "aegis_benign_feature_counts")

        self._malicious_features = (
            ctypes.c_uint64 * self.FEATURE_COUNT
        ).in_dll(self.dll, "aegis_malicious_feature_counts")

    def select_analysis_path(self, source):
        """Select packet or OCR processing path through the NASM MUX."""
        routes = {
            "NETWORK_PACKET": 0,
            "OCR_TEXT_OR_IMAGE": 1,
        }
        if source not in routes:
            raise ValueError(f"Unsupported analysis source: {source}")

        # MUX inputs are route identifiers:
        # 1 = network packet path, 2 = OCR/text path.
        candidates = (ctypes.c_uint64 * 2)(1, 2)
        status = ctypes.c_uint32(0xFFFFFFFF)
        selected = int(
            self._mux_select(
                candidates,
                2,
                routes[source],
                ctypes.byref(status),
            )
        )

        if status.value != 0 or selected not in (1, 2):
            raise RuntimeError("NASM MUX path selection failed.")

        return {
            "source": source,
            "selector": routes[source],
            "path_code": selected,
            "path": {
                1: "NETWORK_PACKET",
                2: "OCR_TEXT_OR_IMAGE",
            }[selected],
            "selector_engine": "NASM x86-64 MUX",
        }

    def probability_ratio_q32(self, numerator, denominator):
        numerator = int(numerator)
        denominator = int(denominator)
        if denominator <= 0 or numerator < 0 or numerator > denominator:
            raise ValueError("Invalid ratio.")
        return int(self._ratio(numerator, denominator))

    def fixed_log2_q16(self, probability_q32):
        value = int(probability_q32)
        if not 0 < value <= 0x100000000:
            raise ValueError("Probability must be in (0, 1].")
        return int(self._log2(value))

    def analyze(self, feature_mask):
        feature_mask = int(feature_mask)
        if not 0 <= feature_mask <= 0xFF:
            raise ValueError("Feature mask must be between 0 and 255.")

        output = ThreatAnalysisResult()
        returned = int(self._analyze(feature_mask, ctypes.byref(output)))

        if returned not in self.DECISIONS or output.decision != returned:
            raise RuntimeError("Invalid NASM classification result.")

        return {
            "decision": self.DECISIONS[output.decision],
            "decision_code": output.decision,
            "malicious_probability": output.malicious_probability,
            "benign_log_score": output.benign_log_score,
            "malicious_log_score": output.malicious_log_score,
        }

    def probability_policy(self, probability_basis_points):
        probability = int(probability_basis_points)
        if not 0 <= probability <= 10000:
            raise ValueError("Probability must be between 0 and 10000.")

        output = ThreatPolicyResult()
        returned = int(self._policy(probability, ctypes.byref(output)))

        if returned < 0:
            raise ValueError("NASM probability policy rejected input.")

        if output.severity not in self.SEVERITIES:
            raise RuntimeError("Invalid severity.")
        if output.recommendation not in self.RECOMMENDATIONS:
            raise RuntimeError("Invalid recommendation.")

        return {
            "severity": self.SEVERITIES[output.severity],
            "severity_code": output.severity,
            "recommendation": self.RECOMMENDATIONS[output.recommendation],
            "recommendation_code": output.recommendation,
        }

    def load_training_records(self, records):
        """
        Load validated labeled training records into DLL memory.
        Record fields:
          feature_mask: 0..255
          class_label: 0 benign / 1 malicious
          source_type: 1..4
          split: 0 train / 1 validation / 2 test

        Only split=0 records contribute to model counters.
        This updates process memory, not the DLL file on disk.
        """
        benign_features = [0] * self.FEATURE_COUNT
        malicious_features = [0] * self.FEATURE_COUNT
        benign_count = 0
        malicious_count = 0
        accepted = 0
        non_training = 0

        for index, record in enumerate(records):
            if not isinstance(record, dict):
                raise ValueError(f"Record {index}: expected an object.")

            required = {"feature_mask", "class_label", "source_type", "split"}
            if not required.issubset(record):
                raise ValueError(f"Record {index}: missing required fields.")

            values = {}
            for key in required:
                value = record[key]
                if isinstance(value, bool) or not isinstance(value, int):
                    raise ValueError(f"Record {index}: {key} must be an integer.")
                values[key] = value

            mask = values["feature_mask"]
            label = values["class_label"]
            source = values["source_type"]
            split = values["split"]

            if not 0 <= mask <= 0xFF:
                raise ValueError(f"Record {index}: feature_mask out of range.")
            if label not in (0, 1):
                raise ValueError(f"Record {index}: class_label must be 0 or 1.")
            if source not in self.SOURCE_TYPES:
                raise ValueError(f"Record {index}: invalid source_type.")
            if split not in self.SPLITS:
                raise ValueError(f"Record {index}: invalid split.")

            if split != 0:
                non_training += 1
                continue

            accepted += 1
            if label == 0:
                benign_count += 1
                target = benign_features
            else:
                malicious_count += 1
                target = malicious_features

            for bit in range(self.FEATURE_COUNT):
                if mask & (1 << bit):
                    target[bit] += 1

        if accepted > 0 and (benign_count == 0 or malicious_count == 0):
            raise ValueError(
                "Training requires at least one BENIGN and one MALICIOUS record."
            )

        # Publish only after every record has passed validation.
        with self._training_lock:
            for index in range(self.FEATURE_COUNT):
                self._benign_features[index] = benign_features[index]
                self._malicious_features[index] = malicious_features[index]

            self._benign_count.value = benign_count
            self._malicious_count.value = malicious_count
            self._total_count.value = accepted

        return {
            "training_records_loaded": accepted,
            "benign_records": benign_count,
            "malicious_records": malicious_count,
            "non_training_records_ignored": non_training,
            "classification_ready": accepted > 0,
            "storage": "DLL process memory",
        }

    def load_training_file(self, file_path):
        path = Path(file_path).resolve()
        if not path.is_file():
            raise FileNotFoundError(str(path))

        records = []
        with path.open("r", encoding="utf-8-sig") as stream:
            for line_number, line in enumerate(stream, 1):
                if not line.strip():
                    continue
                try:
                    records.append(json.loads(line))
                except json.JSONDecodeError as exc:
                    raise ValueError(
                        f"Invalid JSON on line {line_number}: {exc}"
                    ) from exc

        result = self.load_training_records(records)
        result["file"] = str(path)
        return result

    @property
    def training_status(self):
        total = int(self._total_count.value)
        if total == 0:
            return "NOT_TRAINED"
        if self._benign_count.value == 0 or self._malicious_count.value == 0:
            return "INCOMPLETE"
        return "LOADED_IN_MEMORY"

    @property
    def classification_ready(self):
        return (
            self._total_count.value > 0
            and self._benign_count.value > 0
            and self._malicious_count.value > 0
        )

    def training_summary(self):
        return {
            "total_training_records": int(self._total_count.value),
            "benign_records": int(self._benign_count.value),
            "malicious_records": int(self._malicious_count.value),
            "benign_feature_counts": [
                int(x) for x in self._benign_features
            ],
            "malicious_feature_counts": [
                int(x) for x in self._malicious_features
            ],
            "training_status": self.training_status,
            "classification_ready": self.classification_ready,
        }

    def status(self):
        return {
            "engine": "AEGIS NASM Threat Engine",
            "loaded": True,
            "mux_loaded": True,
            "mux_dll": str(self.mux_dll_path),
            "mux_function": "aegis_mux_select",
            "dll": str(self.dll_path),
            "training_status": self.training_status,
            "classification_ready": self.classification_ready,
            "training": self.training_summary(),
            "functions": [
                "aegis_probability_ratio_q32",
                "aegis_fixed_log2_q32",
                "aegis_threat_analyze",
                "aegis_probability_policy",
            ],
        }
