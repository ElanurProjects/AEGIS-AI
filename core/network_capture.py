
import threading
import time
from collections import deque
from datetime import datetime, timezone

from scapy.all import sniff, IP, IPv6, TCP, UDP, ICMP

try:
    from scapy.layers.inet6 import ICMPv6
except ImportError:
    ICMPv6 = None


class AegisNetworkCapture:
    """
    AEGIS AI - Real-Time Network Capture Engine

    Scapy + Npcap ile canlı IPv4 / IPv6 paket yakalama.
    Paketleri callback üzerinden AEGIS analiz motoruna aktarır.

    Payload saklanmaz.
    Yalnızca yetkili olunan ağlarda kullanılmalıdır.
    """

    DEFAULT_INTERFACE = (
        r"\Device\NPF_{41208564-CD4B-46B1-81B8-A0B54531CA22}"
    )

    def __init__(
        self,
        interface=None,
        packet_callback=None,
        callback=None
    ):
        self.interface = interface or self.DEFAULT_INTERFACE

        self.packet_callback = packet_callback or callback

        self.running = False
        self.capture_thread = None
        self.stop_event = threading.Event()
        self.lock = threading.RLock()

        self.total_packets = 0
        self.total_bytes = 0

        self.protocol_counts = {
            "TCP": 0,
            "UDP": 0,
            "ICMP": 0,
            "OTHER": 0
        }

        self.error_message = None
        self.callback_error = None

        self.start_time = None
        self.last_packet_time = None

        self.interval_packets = 0
        self.packets_per_second = 0.0

        # Son bir saniyedeki paket zamanları.
        self.packet_times = deque()

    # -------------------------------------------------
    # PACKET EXTRACTION
    # -------------------------------------------------

    def _extract_packet(self, packet):

        source = "UNKNOWN"
        destination = "UNKNOWN"

        protocol = "OTHER"

        source_port = None
        destination_port = None

        tcp_flags = None
        ttl = None
        ip_version = None

        if IP in packet:
            source = packet[IP].src
            destination = packet[IP].dst
            ttl = int(packet[IP].ttl)
            ip_version = 4

        elif IPv6 in packet:
            source = packet[IPv6].src
            destination = packet[IPv6].dst
            ttl = int(packet[IPv6].hlim)
            ip_version = 6

        if TCP in packet:
            protocol = "TCP"
            source_port = int(packet[TCP].sport)
            destination_port = int(packet[TCP].dport)
            tcp_flags = str(packet[TCP].flags)

        elif UDP in packet:
            protocol = "UDP"
            source_port = int(packet[UDP].sport)
            destination_port = int(packet[UDP].dport)

        elif (
            ICMP in packet
            or (
                ICMPv6 is not None
                and ICMPv6 in packet
            )
        ):
            protocol = "ICMP"

        return {
            "timestamp": datetime.now(
                timezone.utc
            ).isoformat(),

            "source_ip": source,
            "destination_ip": destination,

            "protocol": protocol,
            "packet_size": len(packet),

            "source_port": source_port,
            "destination_port": destination_port,

            "tcp_flags": tcp_flags,

            "ttl": ttl,
            "ip_version": ip_version,

            "capture_source": "LIVE",
            "analysis_source": "LIVE",
            "source": "LIVE"
        }

    # -------------------------------------------------
    # LIVE RATE CALCULATION
    # -------------------------------------------------

    def _update_packet_rate(self, now):

        self.packet_times.append(now)

        while (
            self.packet_times
            and now - self.packet_times[0] > 1.0
        ):
            self.packet_times.popleft()

        self.packets_per_second = round(
            len(self.packet_times),
            2
        )

        if self.last_packet_time is None:
            self.last_packet_time = now

        elapsed = now - self.last_packet_time

        self.interval_packets += 1

        if elapsed >= 1.0:
            self.interval_packets = 0
            self.last_packet_time = now

    # -------------------------------------------------
    # PACKET HANDLER
    # -------------------------------------------------

    def _handle_packet(self, packet):

        if self.stop_event.is_set():
            return

        try:
            data = self._extract_packet(packet)
            now = time.monotonic()

            with self.lock:

                self.total_packets += 1
                self.total_bytes += data["packet_size"]

                protocol = data["protocol"]

                if protocol not in self.protocol_counts:
                    protocol = "OTHER"

                self.protocol_counts[protocol] += 1

                self._update_packet_rate(now)

                data["packet_rate"] = self.packets_per_second

                data["capture_statistics"] = {
                    "total_packets": self.total_packets,
                    "total_bytes": self.total_bytes,
                    "packets_per_second": self.packets_per_second
                }

            # Analiz callback'i kilit dışında çalışır.
            if self.packet_callback:

                try:
                    self.packet_callback(data)

                except Exception as error:
                    with self.lock:
                        self.callback_error = str(error)

        except Exception as error:

            with self.lock:
                self.error_message = str(error)

    # -------------------------------------------------
    # CAPTURE LOOP
    # -------------------------------------------------

    def _capture_loop(self):

        try:
            while not self.stop_event.is_set():

                sniff(
                    iface=self.interface,
                    filter="ip or ip6",
                    prn=self._handle_packet,
                    store=False,
                    timeout=1
                )

        except Exception as error:

            with self.lock:
                self.error_message = str(error)

            self.stop_event.set()

        finally:

            with self.lock:
                self.running = False

    # -------------------------------------------------
    # START
    # -------------------------------------------------

    def start(self):

        with self.lock:

            if self.running:
                return False

            if (
                self.capture_thread
                and self.capture_thread.is_alive()
            ):
                return False

            self.stop_event.clear()

            self.error_message = None
            self.callback_error = None

            self.start_time = time.time()
            self.last_packet_time = time.monotonic()

            self.interval_packets = 0
            self.packets_per_second = 0.0
            self.packet_times.clear()

            self.running = True

            self.capture_thread = threading.Thread(
                target=self._capture_loop,
                name="AEGIS-Network-Capture",
                daemon=True
            )

            self.capture_thread.start()

            return True

    # -------------------------------------------------
    # STOP
    # -------------------------------------------------

    def stop(self):

        self.stop_event.set()

        with self.lock:
            self.running = False

        thread = self.capture_thread

        if (
            thread
            and thread.is_alive()
            and threading.current_thread() != thread
        ):
            thread.join(timeout=3)

        return not (
            thread and thread.is_alive()
        )

    # -------------------------------------------------
    # STATISTICS
    # -------------------------------------------------

    def get_statistics(self):

        with self.lock:

            elapsed = (
                time.time() - self.start_time
                if self.start_time
                else 0
            )

            return {
                "running": self.running,
                "interface": self.interface,

                "total_packets": self.total_packets,
                "total_bytes": self.total_bytes,

                "protocol_counts": (
                    self.protocol_counts.copy()
                ),

                "packets_per_second": (
                    self.packets_per_second
                ),

                "average_packets_per_second": (
                    round(
                        self.total_packets / elapsed,
                        2
                    )
                    if elapsed > 0
                    else 0
                ),

                "error": self.error_message,
                "callback_error": self.callback_error
            }

    # -------------------------------------------------
    # RESET
    # -------------------------------------------------

    def reset_statistics(self):

        with self.lock:

            self.total_packets = 0
            self.total_bytes = 0

            self.protocol_counts = {
                "TCP": 0,
                "UDP": 0,
                "ICMP": 0,
                "OTHER": 0
            }

            self.interval_packets = 0
            self.packets_per_second = 0.0

            self.packet_times.clear()
            self.last_packet_time = time.monotonic()

    # -------------------------------------------------
    # DIRECT TEST
    # -------------------------------------------------


if __name__ == "__main__":

    def display_packet(data):

        print(
            f"\n[{data['timestamp']}] "
            f"[LIVE PACKET]"
        )

        print(
            f"{data['source_ip']} -> "
            f"{data['destination_ip']}"
        )

        print(
            f"PROTOCOL: {data['protocol']} | "
            f"SIZE: {data['packet_size']} bytes | "
            f"RATE: {data['packet_rate']} packets/sec"
        )

        print(
            f"PORTS: {data['source_port']} -> "
            f"{data['destination_port']}"
        )

        print("-" * 65)

    capture = AegisNetworkCapture(
        packet_callback=display_packet
    )

    print("=" * 65)
    print("       AEGIS AI - LIVE NETWORK CAPTURE")
    print("=" * 65)
    print("INTERFACE:", capture.interface)
    print("IPV4 / IPV6: ENABLED")
    print("PAYLOAD STORAGE: DISABLED")
    print("MODE: LIVE")
    print("=" * 65)

    try:

        if capture.start():
            print("[SYSTEM] Capture started. Press CTRL+C to stop.")

            while capture.running:
                time.sleep(0.5)

    except KeyboardInterrupt:
        print("\n[SYSTEM] Stopping capture...")

    finally:
        capture.stop()

    print("\nCAPTURE STATISTICS")
    print(capture.get_statistics())
