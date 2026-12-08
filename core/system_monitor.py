
import copy
import threading
from datetime import datetime

from core.architecture import ArchitectureMonitor
from core.bus_model import SystemBus
from core.memory_model import AegisMemory
from core.pipeline_monitor import PipelineMonitor


class AegisSystemMonitor:

    """
    AEGIS AI - Computer Architecture Monitoring Layer

    Register, bellek, veri yolu, kontrol sinyalleri ve
    pipeline işlemlerini yazılım tabanlı olarak izler.

    Fiziksel CPU register'larını okumaz.
    """

    # Her özellik 8 baytlık ayrı bir bellek alanında tutulur.
    MEMORY_ADDRESSES = (0, 8, 16, 24)

    def __init__(self):
        self._lock = threading.RLock()

        self.architecture = ArchitectureMonitor()
        self.bus = SystemBus()
        self.memory = AegisMemory()
        self.pipeline = PipelineMonitor()

        self.execution_count = 0
        self.last_execution = None
        self.last_error = None

    # --------------------------------------------------
    # HELPERS
    # --------------------------------------------------

    @staticmethod
    def _safe_int(value, default=0):
        try:
            number = int(float(value))
            return max(0, min(number, (1 << 64) - 1))
        except (TypeError, ValueError, OverflowError):
            return default

    @staticmethod
    def _decision_number(value, default=0):
        if isinstance(value, str):
            return {
                "NORMAL": 0,
                "WARNING": 1,
                "CRITICAL": 2
            }.get(value.upper(), default)

        number = AegisSystemMonitor._safe_int(value, default)
        return number if number in (0, 1, 2) else default

    @staticmethod
    def _decision_name(value):
        return {
            0: "NORMAL",
            1: "WARNING",
            2: "CRITICAL"
        }.get(value, "UNKNOWN")

    @staticmethod
    def _as_dict(value):
        return value if isinstance(value, dict) else {}

    def _get_analysis_data(self, packet, result):
        """
        Controller tarafından üretilen features sözlüğünü
        ham paket alanlarından önce kullanır.
        """

        features = self._as_dict(result.get("features"))

        return {
            "packet_size": self._safe_int(
                features.get(
                    "packet_size",
                    packet.get("packet_size", packet.get("size", 0))
                )
            ),
            "packet_rate": self._safe_int(
                features.get(
                    "packet_rate",
                    packet.get("packet_rate", 0)
                )
            ),
            "failed_connections": self._safe_int(
                features.get(
                    "failed_connections",
                    packet.get("failed_connections", 0)
                )
            ),
            "unusual_port": self._safe_int(
                features.get(
                    "unusual_port",
                    packet.get("unusual_port", 0)
                )
            )
        }

    def _get_assembly_data(self, result):
        assembly = self._as_dict(result.get("assembly"))

        available = assembly.get("available")

        if available is None:
            available = result.get("assembly_available")

        mask_value = assembly.get(
            "feature_mask",
            result.get("feature_mask")
        )

        decision_value = assembly.get(
            "decision",
            result.get("assembly_decision")
        )

        valid = (
            available is True
            and mask_value is not None
            and decision_value is not None
        )

        if available is None:
            # Eski sonuç biçimleri için bilgi bilinmiyor.
            valid = (
                mask_value is not None
                and decision_value is not None
            )

        return {
            "available": bool(valid),
            "feature_mask": self._safe_int(mask_value),
            "decision": self._decision_number(decision_value),
            "risk_score": self._safe_int(
                assembly.get("risk_score", 0)
            )
        }

    def _transfer_address(self, address):
        """
        Bellek erişim adresini adres yoluna aktarır.
        """

        transfer = getattr(self.bus, "transfer_address", None)

        if callable(transfer):
            transfer(self._safe_int(address))

    def _send_signal(self, signal):
        self.bus.send_control_signal(signal)

    def _write_and_read_memory(self, values):
        """
        Dört özelliği belleğe ayrı 8 baytlık alanlar halinde
        yazar ve aynı adreslerden geri okur.
        """

        if len(values) != len(self.MEMORY_ADDRESSES):
            raise ValueError(
                "Bellek için tam olarak dört değer gerekli."
            )

        # MEMORY WRITE
        for address, value in zip(
            self.MEMORY_ADDRESSES,
            values
        ):
            safe_value = self._safe_int(value)

            self._transfer_address(address)
            self.memory.write(address, safe_value)

        self._send_signal("MEM_WRITE")

        # MEMORY READ
        memory_values = []

        for address in self.MEMORY_ADDRESSES:
            self._transfer_address(address)

            data = self.memory.read(address, size=8)

            value = int.from_bytes(
                data,
                byteorder="little",
                signed=False
            )

            memory_values.append(value)

        self._send_signal("MEM_READ")

        return memory_values

    def _transfer_register_inputs(self, values):
        register_names = ("RCX", "RDX", "R8", "R9")

        for register, value in zip(register_names, values):
            self.bus.transfer_data(
                "MEMORY",
                register,
                self._safe_int(value)
            )

    def _transfer_assembly_result(self, feature_mask, decision):
        packed_result = (decision << 4) | feature_mask

        self.bus.transfer_data(
            "ASSEMBLY",
            "RAX",
            packed_result
        )

        return packed_result

    def _run_pipeline(self, analysis_type, values, assembly):
        payload = {
            "analysis_type": analysis_type,
            **values,
            "feature_mask": assembly["feature_mask"],
            "decision": assembly["decision"],
            "assembly_available": assembly["available"]
        }

        payload["packed_result"] = (
            (assembly["decision"] << 4)
            | assembly["feature_mask"]
        )

        return self.pipeline.start_cycle(payload)

    def _create_snapshot(
        self,
        analysis_type,
        values,
        assembly,
        cycle,
        packet_info=None
    ):
        self.execution_count += 1

        self.last_execution = {
            "timestamp": datetime.now().astimezone().isoformat(
                timespec="seconds"
            ),
            "execution": self.execution_count,
            "analysis_type": analysis_type,
            "assembly_available": assembly["available"],
            "registers": self.architecture.get_register_state(),
            "memory": self.memory.statistics(),
            "bus": self.bus.get_status(),
            "pipeline": cycle,
            "features": dict(values),
            "result": {
                "feature_mask": assembly["feature_mask"],
                "decision": assembly["decision"],
                "decision_name": self._decision_name(
                    assembly["decision"]
                ),
                "risk_score": assembly["risk_score"],
                "packed_result": (
                    (assembly["decision"] << 4)
                    | assembly["feature_mask"]
                ),
                "assembly_available": assembly["available"]
            },
            "packet": copy.deepcopy(packet_info)
        }

        return copy.deepcopy(self.last_execution)

    # --------------------------------------------------
    # NETWORK PROCESSING
    # --------------------------------------------------

    def process_network_result(self, packet, result):
        if not isinstance(packet, dict):
            raise TypeError("packet dictionary olmalıdır.")

        if not isinstance(result, dict):
            raise TypeError("result dictionary olmalıdır.")

        with self._lock:
            try:
                values = self._get_analysis_data(packet, result)
                assembly = self._get_assembly_data(result)

                self.architecture.load_network_features(
                    values["packet_size"],
                    values["packet_rate"],
                    values["failed_connections"],
                    values["unusual_port"]
                )

                self._send_signal("REGISTER_LOAD")

                memory_values = self._write_and_read_memory([
                    values["packet_size"],
                    values["packet_rate"],
                    values["failed_connections"],
                    values["unusual_port"]
                ])

                self._transfer_register_inputs(memory_values)

                self._send_signal("ALU_ENABLE")

                self.architecture.update_result({
                    "feature_mask": assembly["feature_mask"],
                    "decision": assembly["decision"]
                })

                packed_result = self._transfer_assembly_result(
                    assembly["feature_mask"],
                    assembly["decision"]
                )

                self._send_signal("CONTROL_DECISION")

                cycle = self._run_pipeline(
                    "NETWORK",
                    values,
                    assembly
                )

                packet_info = {
                    "source_ip": packet.get(
                        "source_ip",
                        packet.get("src_ip", "UNKNOWN")
                    ),
                    "destination_ip": packet.get(
                        "destination_ip",
                        packet.get("dst_ip", "UNKNOWN")
                    ),
                    "protocol": packet.get("protocol", "UNKNOWN"),
                    "source_port": packet.get("source_port"),
                    "destination_port": packet.get(
                        "destination_port",
                        packet.get("dst_port")
                    ),
                    "analysis_source": packet.get(
                        "analysis_source",
                        "UNKNOWN"
                    ),
                    "packet_size": values["packet_size"],
                    "packet_rate": values["packet_rate"]
                }

                snapshot = self._create_snapshot(
                    "NETWORK",
                    values,
                    assembly,
                    cycle,
                    packet_info
                )

                snapshot["result"]["packed_result"] = packed_result

                self.last_error = None
                return snapshot

            except Exception as error:
                self.last_error = str(error)
                raise

    # --------------------------------------------------
    # VISUAL PROCESSING
    # --------------------------------------------------

    def _extract_visual_features(self, result):
        features = self._as_dict(
            result.get("visual_features")
        )

        assembly = self._as_dict(result.get("assembly"))

        mask = self._safe_int(
            assembly.get(
                "feature_mask",
                result.get("feature_mask", 0)
            )
        )

        def read_feature(name, fallback_key, bit):
            value = features.get(
                name,
                result.get(fallback_key, (mask >> bit) & 1)
            )

            return int(bool(self._safe_int(value)))

        return {
            "phishing": read_feature(
                "phishing", "phishing_detected", 0
            ),
            "urgency": read_feature(
                "urgency", "urgency_detected", 1
            ),
            "malware": read_feature(
                "malware", "malware_detected", 2
            ),
            "suspicious_url": read_feature(
                "suspicious_url", "suspicious_url_detected", 3
            )
        }

    def process_visual_result(self, result):
        if not isinstance(result, dict):
            raise TypeError(
                "Görsel analiz sonucu dictionary olmalıdır."
            )

        with self._lock:
            try:
                visual = self._extract_visual_features(result)

                values = {
                    "phishing": visual["phishing"],
                    "urgency": visual["urgency"],
                    "malware": visual["malware"],
                    "suspicious_url": visual["suspicious_url"]
                }

                assembly = self._get_assembly_data(result)

                self.architecture.load_visual_features([
                    visual["phishing"],
                    visual["urgency"],
                    visual["malware"],
                    visual["suspicious_url"]
                ])

                self._send_signal("REGISTER_LOAD")

                memory_values = self._write_and_read_memory([
                    visual["phishing"],
                    visual["urgency"],
                    visual["malware"],
                    visual["suspicious_url"]
                ])

                self._transfer_register_inputs(memory_values)

                self._send_signal("ALU_ENABLE")

                self.architecture.update_result({
                    "feature_mask": assembly["feature_mask"],
                    "decision": assembly["decision"]
                })

                packed_result = self._transfer_assembly_result(
                    assembly["feature_mask"],
                    assembly["decision"]
                )

                self._send_signal("CONTROL_DECISION")

                cycle = self._run_pipeline(
                    "VISUAL",
                    values,
                    assembly
                )

                packet_info = {
                    "file": result.get(
                        "file",
                        result.get("filename", "UNKNOWN")
                    ),
                    "visual_features": dict(visual)
                }

                snapshot = self._create_snapshot(
                    "VISUAL",
                    values,
                    assembly,
                    cycle,
                    packet_info
                )

                snapshot["result"]["packed_result"] = packed_result

                self.last_error = None
                return snapshot

            except Exception as error:
                self.last_error = str(error)
                raise

    # --------------------------------------------------
    # STATUS
    # --------------------------------------------------

    def get_status(self):
        with self._lock:
            return {
                "architecture": self.architecture.get_architecture_status(),
                "registers": self.architecture.get_register_state(),
                "memory": self.memory.statistics(),
                "bus": self.bus.get_status(),
                "pipeline": self.pipeline.get_status(),
                "execution_count": self.execution_count,
                "last_execution": copy.deepcopy(self.last_execution),
                "last_error": self.last_error
            }

    # --------------------------------------------------
    # RESET
    # --------------------------------------------------

    def reset(self):
        with self._lock:
            self.architecture.reset()

            if hasattr(self.bus, "reset"):
                self.bus.reset()
            else:
                self.bus = SystemBus()

            self.memory.clear()
            self.pipeline.reset()

            self.execution_count = 0
            self.last_execution = None
            self.last_error = None
