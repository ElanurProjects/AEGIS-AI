from collections import defaultdict, deque
from datetime import datetime, timezone
from threading import RLock
import time


class AegisPacketAnalyzer:
    """
    AEGIS AI - Network Feature Extraction Engine

    GerÃ§ek aÄŸ paketlerinden mimari analiz iÃ§in Ã¶zellik Ã§Ä±karÄ±r.

    - Paket iÃ§eriklerini saklamaz.
    - Kaynak IP bazÄ±nda paket hÄ±zÄ±nÄ± hesaplar.
    - TCP RST gÃ¶stergelerini takip eder.
    - Hedef portlarÄ± deÄŸerlendirir.
    - LIVE ve LAB kaynaklarÄ±nÄ± ayÄ±rÄ±r.

    Not:
    TCP RST sayÄ±sÄ± baÅŸarÄ±sÄ±z baÄŸlantÄ±larÄ±n kesin kanÄ±tÄ± deÄŸildir.
    Bu deÄŸer baÄŸlantÄ± sÄ±fÄ±rlama gÃ¶stergesi olarak kullanÄ±lÄ±r.
    """

    WINDOW_SECONDS = 1.0
    FAILURE_WINDOW_SECONDS = 10.0

    COMMON_SERVICE_PORTS = {
        20, 21, 22, 23, 25, 53, 67, 68, 80, 110, 123,
        143, 161, 162, 389, 443, 445, 465, 587, 993,
        995, 1433, 3306, 3389, 5432, 5353, 5355,
        5900, 8080, 8443, 8888, 1900
    }

    def __init__(self):

        self.packet_windows = defaultdict(deque)
        self.failure_windows = defaultdict(deque)

        self.total_analyzed = 0
        self.live_analyzed = 0
        self.lab_analyzed = 0

        self.last_analysis = None

        self.lock = RLock()

    # -------------------------------------------------
    # SAFE CONVERSION
    # -------------------------------------------------

    @staticmethod
    def _safe_int(value, default=0):

        try:
            return int(value)
        except (TypeError, ValueError, OverflowError):
            return default

    @staticmethod
    def _get_source(packet):

        return str(
            packet.get("source_ip", "UNKNOWN")
        )

    @staticmethod
    def _get_protocol(packet):

        return str(
            packet.get("protocol", "OTHER")
        ).upper()

    # -------------------------------------------------
    # PACKET ANALYSIS
    # -------------------------------------------------

    def analyze(self, packet):

        if not isinstance(packet, dict):
            raise TypeError(
                "Packet dictionary olmalÄ±dÄ±r."
            )

        now = time.monotonic()

        source_ip = self._get_source(packet)
        protocol = self._get_protocol(packet)

        packet_size = self._safe_int(
            packet.get("packet_size", 0)
        )

        if packet_size < 0:
            packet_size = 0

        destination_port = packet.get(
            "destination_port",
            packet.get("dst_port")
        )

        if destination_port is not None:

            destination_port = self._safe_int(
                destination_port,
                -1
            )

            if not 0 <= destination_port <= 65535:
                destination_port = None

        tcp_flags = str(
            packet.get("tcp_flags") or ""
        ).upper()

        capture_source = str(
            packet.get(
                "analysis_source",
                packet.get("capture_source", "UNKNOWN")
            )
        ).upper()

        # -------------------------------------------------
        # SOURCE-SPECIFIC WINDOWS
        # -------------------------------------------------

        # LAB and LIVE must not share rolling windows.

        source_key = (
            capture_source,
            source_ip
        )

        with self.lock:

            # PACKET RATE

            packet_window = self.packet_windows[
                source_key
            ]

            packet_window.append(now)

            while (
                packet_window
                and now - packet_window[0]
                > self.WINDOW_SECONDS
            ):
                packet_window.popleft()

            packet_rate = len(packet_window)

            # TCP RESET INDICATORS

            failure_window = self.failure_windows[
                source_key
            ]

            if protocol == "TCP" and "R" in tcp_flags:
                failure_window.append(now)

            while (
                failure_window
                and now - failure_window[0]
                > self.FAILURE_WINDOW_SECONDS
            ):
                failure_window.popleft()

            failed_connections = len(
                failure_window
            )

            # NATIVE NASM PACKET FEATURE EXTRACTION

            from ai_engine.assembly_bridge import run_packet_feature_flags

            assembly_feature_mask = run_packet_feature_flags(
                packet_size,
                packet_rate,
                failed_connections,
                destination_port if destination_port is not None else 0,
                int(destination_port is not None)
            )

            unusual_port = (assembly_feature_mask >> 3) & 1
            # FEATURES

            features = {
                "packet_size": packet_size,
                "packet_rate": packet_rate,
                "failed_connections": failed_connections,
                "unusual_port": unusual_port,
                "assembly_feature_mask": assembly_feature_mask
            }

            self.total_analyzed += 1

            if capture_source == "LIVE":
                self.live_analyzed += 1

            elif capture_source == "LAB":
                self.lab_analyzed += 1

            self.last_analysis = (
                datetime.now(timezone.utc).isoformat()
            )

        # -------------------------------------------------
        # ANALYSIS RESULT
        # -------------------------------------------------

        result = dict(packet)

        result["features"] = features

        result["packet_size"] = packet_size
        result["packet_rate"] = packet_rate

        result["failed_connections"] = (
            failed_connections
        )

        result["unusual_port"] = unusual_port
        result["assembly_feature_mask"] = assembly_feature_mask

        result["analysis_source"] = capture_source

        result["feature_explanations"] = {
            "large_packet": bool(assembly_feature_mask & 1),
            "high_packet_rate": bool(assembly_feature_mask & 2),
            "connection_resets": bool(assembly_feature_mask & 4),
            "uncommon_destination_port": bool(assembly_feature_mask & 8)
        }

        result["analysis_metadata"] = {

            "source_ip": source_ip,

            "protocol": protocol,

            "destination_port": destination_port,

            "capture_source": capture_source,

            "payload_stored": False,

            "analysis_timestamp": self.last_analysis
        }

        return result

    # -------------------------------------------------
    # STATISTICS
    # -------------------------------------------------

    def get_statistics(self):

        with self.lock:

            return {
                "total_analyzed": self.total_analyzed,

                "live_analyzed": self.live_analyzed,

                "lab_analyzed": self.lab_analyzed,

                "tracked_sources": len(
                    self.packet_windows
                ),

                "last_analysis": self.last_analysis
            }

    # -------------------------------------------------
    # RESET
    # -------------------------------------------------

    def reset(self):

        with self.lock:

            self.packet_windows.clear()
            self.failure_windows.clear()

            self.total_analyzed = 0
            self.live_analyzed = 0
            self.lab_analyzed = 0

            self.last_analysis = None


# -------------------------------------------------
# DIRECT TEST
# -------------------------------------------------

if __name__ == "__main__":

    analyzer = AegisPacketAnalyzer()

    test_packets = [

        {
            "source_ip": "192.168.1.10",
            "destination_ip": "192.168.1.20",
            "protocol": "TCP",
            "packet_size": 1500,
            "destination_port": 443,
            "tcp_flags": "S",
            "capture_source": "LAB"
        },

        {
            "source_ip": "192.168.1.10",
            "destination_ip": "192.168.1.20",
            "protocol": "TCP",
            "packet_size": 900,
            "destination_port": 443,
            "tcp_flags": "R",
            "capture_source": "LAB"
        }
    ]

    print("=" * 60)
    print("AEGIS AI - PACKET FEATURE ANALYZER")
    print("=" * 60)

    for packet in test_packets:

        result = analyzer.analyze(packet)

        print("\nSOURCE:", result["source_ip"])

        print(
            "FEATURES:",
            result["features"]
        )

        print(
            "EXPLANATIONS:",
            result["feature_explanations"]
        )

    print(
        "\nSTATISTICS:",
        analyzer.get_statistics()
    )
