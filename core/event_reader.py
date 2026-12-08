
from datetime import datetime
import threading
from copy import deepcopy


class EventReader:
    """
    AEGIS AI - Event Management

    Ağ ve laboratuvar analiz olaylarını takip eder.
    Olayların oluşturulması, güncellenmesi, aranması
    ve istatistiklerinin alınmasını sağlar.
    """

    def __init__(self, max_events=10000):

        self.events = []

        self.event_counter = 0

        self.max_events = max(1, int(max_events))

        self._lock = threading.RLock()

    # --------------------------------------------------
    # VALIDATION
    # --------------------------------------------------

    @staticmethod
    def _safe_int(value, field_name):

        if isinstance(value, bool):
            raise ValueError(
                f"{field_name} must be an integer."
            )

        try:
            result = int(value)
        except (TypeError, ValueError, OverflowError):
            raise ValueError(
                f"Invalid value for {field_name}."
            )

        if result < 0:
            raise ValueError(
                f"{field_name} cannot be negative."
            )

        return result

    # --------------------------------------------------
    # CREATE EVENT
    # --------------------------------------------------

    def create_event(
        self,
        source_ip,
        packet_size,
        packet_rate,
        failed_connections,
        unusual_port,
        analysis_source="LIVE",
        protocol="UNKNOWN",
        destination_ip=None
    ):

        packet_size = self._safe_int(
            packet_size,
            "packet_size"
        )

        packet_rate = self._safe_int(
            packet_rate,
            "packet_rate"
        )

        failed_connections = self._safe_int(
            failed_connections,
            "failed_connections"
        )

        unusual_port = self._safe_int(
            unusual_port,
            "unusual_port"
        )

        if unusual_port not in (0, 1):
            raise ValueError(
                "unusual_port must be 0 or 1."
            )

        analysis_source = str(
            analysis_source
        ).upper()

        if analysis_source not in (
            "LIVE",
            "LAB",
            "VISION",
            "INTEGRATED"
        ):
            analysis_source = "UNKNOWN"

        with self._lock:

            self.event_counter += 1

            event = {
                "id": self.event_counter,

                "timestamp": datetime.now().isoformat(
                    timespec="seconds"
                ),

                "source": analysis_source,

                "source_ip": str(source_ip),

                "destination_ip": (
                    str(destination_ip)
                    if destination_ip is not None
                    else "UNKNOWN"
                ),

                "protocol": str(protocol).upper(),

                "packet_size": packet_size,

                "packet_rate": packet_rate,

                "failed_connections": failed_connections,

                "unusual_port": unusual_port,

                "status": "PENDING",

                "result": None
            }

            self.events.append(event)

            # Bellek kullanımını sınırlı tut.
            if len(self.events) > self.max_events:
                self.events.pop(0)

            return deepcopy(event)

    # --------------------------------------------------
    # UPDATE EVENT
    # --------------------------------------------------

    def update_event(
        self,
        event_id,
        status,
        result=None
    ):

        with self._lock:

            for event in self.events:

                if event["id"] == event_id:

                    event["status"] = str(
                        status
                    ).upper()

                    event["result"] = deepcopy(
                        result
                    )

                    event["updated_at"] = (
                        datetime.now().isoformat(
                            timespec="seconds"
                        )
                    )

                    return deepcopy(event)

            return None

    # --------------------------------------------------
    # GET EVENTS
    # --------------------------------------------------

    def get_events(self, limit=100):

        limit = int(limit)

        if limit < 0:
            raise ValueError(
                "Limit cannot be negative."
            )

        with self._lock:

            if limit == 0:
                return []

            return deepcopy(
                list(reversed(self.events[-limit:]))
            )

    # --------------------------------------------------
    # GET EVENT BY ID
    # --------------------------------------------------

    def get_event(self, event_id):

        with self._lock:

            for event in self.events:

                if event["id"] == event_id:
                    return deepcopy(event)

            return None

    # --------------------------------------------------
    # SEARCH EVENTS
    # --------------------------------------------------

    def search_events(
        self,
        source=None,
        status=None,
        source_ip=None
    ):

        with self._lock:

            results = list(self.events)

            if source:

                source = str(source).upper()

                results = [
                    event for event in results
                    if event["source"] == source
                ]

            if status:

                status = str(status).upper()

                results = [
                    event for event in results
                    if event["status"] == status
                ]

            if source_ip:

                source_ip = str(source_ip)

                results = [
                    event for event in results
                    if event["source_ip"] == source_ip
                ]

            return deepcopy(
                list(reversed(results))
            )

    # --------------------------------------------------
    # STATISTICS
    # --------------------------------------------------

    def get_statistics(self):

        with self._lock:

            return {
                "total": len(self.events),

                "pending": sum(
                    1 for event in self.events
                    if event["status"] == "PENDING"
                ),

                "completed": sum(
                    1 for event in self.events
                    if event["status"] == "COMPLETED"
                ),

                "failed": sum(
                    1 for event in self.events
                    if event["status"] == "FAILED"
                ),

                "live": sum(
                    1 for event in self.events
                    if event["source"] == "LIVE"
                ),

                "lab": sum(
                    1 for event in self.events
                    if event["source"] == "LAB"
                ),

                "vision": sum(
                    1 for event in self.events
                    if event["source"] == "VISION"
                )
            }

    # --------------------------------------------------
    # CLEAR
    # --------------------------------------------------

    def clear(self):

        with self._lock:

            self.events.clear()

            self.event_counter = 0

    # --------------------------------------------------
    # EXPORT SNAPSHOT
    # --------------------------------------------------

    def export_events(self):

        with self._lock:

            return deepcopy(self.events)

