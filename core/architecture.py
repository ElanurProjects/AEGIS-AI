
import threading


class ArchitectureMonitor:
    """
    AEGIS AI - CISC x86-64 Architecture Model

    Yazılım tabanlı register ve işlem sonucu modelidir.
    Fiziksel CPU register'larını okumaz.

    Register mapping:
    RCX : packet_size / phishing
    RDX : packet_rate / urgency
    R8  : failed_connections / malware
    R9  : unusual_port / suspicious_url
    RAX : Assembly işlem sonucu
    R10 : Feature mask
    """

    UINT64_MAX = (1 << 64) - 1

    def __init__(self):
        self._lock = threading.RLock()

        self.registers = {
            "RCX": 0,
            "RDX": 0,
            "R8": 0,
            "R9": 0,
            "RAX": 0,
            "R10": 0
        }

        self.network_feature_names = [
            "PACKET_SIZE",
            "PACKET_RATE",
            "FAILED_CONNECTIONS",
            "UNUSUAL_PORT"
        ]

        self.visual_feature_names = [
            "PHISHING",
            "URGENCY",
            "MALWARE",
            "SUSPICIOUS_URL"
        ]

        self.last_decision = 0
        self.execution_count = 0
        self.last_analysis_type = None

        self.analysis_counts = {
            "NETWORK": 0,
            "VISUAL": 0
        }

        self.last_network_result = None
        self.last_visual_result = None

    @classmethod
    def _to_int(cls, value):
        try:
            number = int(value)

            if number < 0:
                return 0

            return min(number, cls.UINT64_MAX)

        except (TypeError, ValueError, OverflowError):
            return 0

    def load_network_features(
        self,
        packet_size,
        packet_rate,
        failed_connections,
        unusual_port
    ):
        values = [
            packet_size,
            packet_rate,
            failed_connections,
            unusual_port
        ]

        with self._lock:
            for register, value in zip(
                ("RCX", "RDX", "R8", "R9"),
                values
            ):
                self.registers[register] = self._to_int(value)

            self.last_analysis_type = "NETWORK"
            self.analysis_counts["NETWORK"] += 1

    def load_visual_features(
        self,
        features,
        urgency=None,
        malware=None,
        suspicious_url=None
    ):
        """
        Liste:
            load_visual_features([1, 0, 1, 0])

        Dört parametre:
            load_visual_features(1, 0, 1, 0)
        """

        if (
            urgency is None
            and malware is None
            and suspicious_url is None
        ):
            if not isinstance(features, (list, tuple)):
                raise TypeError(
                    "Görsel özellikler liste veya tuple olmalıdır."
                )

            values = list(features)

        else:
            values = [
                features,
                urgency,
                malware,
                suspicious_url
            ]

        if len(values) != 4:
            raise ValueError(
                "Görsel analiz için dört özellik gereklidir."
            )

        normalized = [
            int(bool(self._to_int(value)))
            for value in values
        ]

        with self._lock:
            for register, value in zip(
                ("RCX", "RDX", "R8", "R9"),
                normalized
            ):
                self.registers[register] = value

            self.last_analysis_type = "VISUAL"
            self.analysis_counts["VISUAL"] += 1

    def update_result(self, result):
        if not isinstance(result, dict):
            raise TypeError(
                "Assembly sonucu dictionary olmalıdır."
            )

        feature_mask = self._to_int(
            result.get("feature_mask", 0)
        )

        decision = self._to_int(
            result.get("decision", 0)
        )

        if decision not in (0, 1, 2):
            raise ValueError(
                "Geçersiz kontrol birimi kararı."
            )

        with self._lock:
            self.registers["R10"] = feature_mask

            # RAX: Bits 0-3 feature mask,
            # Bits 4-5 control decision.
            self.registers["RAX"] = (
                (decision << 4) | feature_mask
            )

            self.last_decision = decision
            self.execution_count += 1

            snapshot = {
                "feature_mask": feature_mask,
                "decision": decision,
                "rax": self.registers["RAX"],
                "r10": self.registers["R10"]
            }

            if self.last_analysis_type == "NETWORK":
                self.last_network_result = dict(snapshot)

            elif self.last_analysis_type == "VISUAL":
                self.last_visual_result = dict(snapshot)

    def get_register(self, register_name):
        register_name = str(register_name).upper()

        with self._lock:
            if register_name not in self.registers:
                raise KeyError(
                    f"Register bulunamadı: {register_name}"
                )

            return self.registers[register_name]

    def get_register_state(self):
        with self._lock:
            return dict(self.registers)

    def get_feature_mask(self):
        with self._lock:
            return self.registers["R10"]

    def get_active_features(self):
        with self._lock:
            mask = self.registers["R10"]

            names = [
                "FEATURE_BIT_0",
                "FEATURE_BIT_1",
                "FEATURE_BIT_2",
                "FEATURE_BIT_3"
            ]

            if self.last_analysis_type == "NETWORK":
                names = self.network_feature_names

            elif self.last_analysis_type == "VISUAL":
                names = self.visual_feature_names

            return [
                name
                for bit, name in enumerate(names)
                if mask & (1 << bit)
            ]

    def get_decision_name(self):
        with self._lock:
            return {
                0: "NORMAL",
                1: "WARNING",
                2: "CRITICAL"
            }.get(self.last_decision, "UNKNOWN")

    def get_architecture_status(self):
        with self._lock:
            return {
                "processor": "CISC x86-64",
                "architecture": "64-bit",
                "registers": dict(self.registers),
                "register_state": dict(self.registers),
                "feature_mask": self.registers["R10"],
                "active_features": self.get_active_features(),
                "decision": self.last_decision,
                "decision_name": self.get_decision_name(),
                "analysis_type": self.last_analysis_type,
                "execution_count": self.execution_count,
                "analysis_counts": dict(self.analysis_counts),
                "last_network_result": (
                    dict(self.last_network_result)
                    if self.last_network_result else None
                ),
                "last_visual_result": (
                    dict(self.last_visual_result)
                    if self.last_visual_result else None
                ),
                "register_mapping": {
                    "RCX": "INPUT_1",
                    "RDX": "INPUT_2",
                    "R8": "INPUT_3",
                    "R9": "INPUT_4",
                    "RAX": "ASSEMBLY_RESULT",
                    "R10": "FEATURE_MASK"
                }
            }

    def reset(self):
        with self._lock:
            for register in self.registers:
                self.registers[register] = 0

            self.last_decision = 0
            self.execution_count = 0
            self.last_analysis_type = None

            self.analysis_counts = {
                "NETWORK": 0,
                "VISUAL": 0
            }

            self.last_network_result = None
            self.last_visual_result = None
