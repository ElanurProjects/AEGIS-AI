
import time
from collections import defaultdict, deque
from datetime import datetime


class SecurityIntelligence:

    def __init__(self, logger=None):
        self.logger = logger
        self.events = deque(maxlen=5000)
        self.connections = defaultdict(int)
        self.port_activity = defaultdict(set)
        self.packet_count = 0
        self.window_start = time.time()

    def analyze_packet(self, packet):
        if not isinstance(packet, dict):
            raise TypeError("Packet dictionary olmalidir.")

        src = str(packet.get("src_ip", "unknown"))
        dst = str(packet.get("dst_ip", "unknown"))
        protocol = str(packet.get("protocol", "UNKNOWN")).upper()

        try:
            port = int(packet.get("dst_port", 0))
            size = int(packet.get("size", 0))
        except (TypeError, ValueError):
            port, size = 0, 0

        reasons = []

        unusual_protocol = int(
            protocol not in ("TCP", "UDP", "ICMP", "UNKNOWN")
        )
        sensitive_port = int(
            port in (23, 445, 3389, 4444, 5555)
        )
        large_packet = int(size > 9000)

        if unusual_protocol:
            reasons.append("Unusual protocol")

        if sensitive_port:
            reasons.append("Sensitive destination port")

        if large_packet:
            reasons.append("Unusually large packet")

        self.connections[src] += 1
        self.port_activity[src].add(port)
        self.packet_count += 1

        port_scan = int(
            len(self.port_activity[src]) >= 20
        )
        high_traffic = int(
            self.connections[src] >= 100
        )

        if port_scan:
            reasons.append("Possible port scanning behavior")

        if high_traffic:
            reasons.append("High packet volume")

        from ai_engine.assembly_bridge import run_intelligence_risk

        risk = run_intelligence_risk(
            unusual_protocol,
            sensitive_port,
            large_packet,
            port_scan,
            high_traffic
        )

        if risk >= 60:
            severity = "HIGH"
        elif risk >= 30:
            severity = "MEDIUM"
        else:
            severity = "LOW"

        event = {
            "timestamp": datetime.now().astimezone().isoformat(),
            "event_type": "NETWORK_SECURITY_ANALYSIS",
            "source_ip": src,
            "destination_ip": dst,
            "protocol": protocol,
            "destination_port": port,
            "packet_size": size,
            "risk_score": risk,
            "severity": severity,
            "reasons": reasons,
            "analysis_source": str(
                packet.get("analysis_source", "LAB")
            ).upper()
        }

        self.events.append(event)

        if severity != "LOW":
            self.save_event(event)

        return event

    def save_event(self, event):
        if self.logger is None:
            print("[SECURITY] Logger not connected:", event, flush=True)
            return False

        severity_map = {
            "HIGH": "CRITICAL",
            "MEDIUM": "WARNING",
            "LOW": "NORMAL"
        }

        try:
            self.logger.log_event(
                event_type="NETWORK_THREAT_DETECTED",
                severity=severity_map.get(
                    event.get("severity"), "WARNING"
                ),
                details=event
            )
            return True
        except Exception as error:
            print("[SECURITY LOGGER ERROR]", error, flush=True)
            return False

    def analyze_pcap(self, filepath):
        try:
            from scapy.all import rdpcap, IP, TCP, UDP
        except ImportError:
            raise RuntimeError(
                "PCAP icin: py -m pip install scapy"
            )

        packets = rdpcap(str(filepath))
        results = []

        for packet in packets:
            if IP not in packet:
                continue

            protocol = "OTHER"
            src_port = 0
            dst_port = 0

            if TCP in packet:
                protocol = "TCP"
                src_port = int(packet[TCP].sport)
                dst_port = int(packet[TCP].dport)
            elif UDP in packet:
                protocol = "UDP"
                src_port = int(packet[UDP].sport)
                dst_port = int(packet[UDP].dport)

            results.append(self.analyze_packet({
                "src_ip": packet[IP].src,
                "dst_ip": packet[IP].dst,
                "src_port": src_port,
                "dst_port": dst_port,
                "protocol": protocol,
                "size": len(packet),
                "analysis_source": "LAB"
            }))

        return {
            "packets_analyzed": len(results),
            "alerts": sum(
                item["severity"] != "LOW" for item in results
            ),
            "results": results
        }

    def summary(self):
        events = list(self.events)

        return {
            "module": "AEGIS SECURITY INTELLIGENCE",
            "packets_analyzed": self.packet_count,
            "events": len(events),
            "high": sum(e["severity"] == "HIGH" for e in events),
            "medium": sum(e["severity"] == "MEDIUM" for e in events),
            "low": sum(e["severity"] == "LOW" for e in events)
        }


