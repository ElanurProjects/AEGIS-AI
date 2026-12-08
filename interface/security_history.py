
import json
import os
from datetime import datetime


PROJECT_ROOT = os.path.dirname(
    os.path.dirname(os.path.abspath(__file__))
)

HISTORY_FILE = os.path.join(
    PROJECT_ROOT,
    "aegis_security_history.json"
)

LOGGER_FILE = os.path.join(
    PROJECT_ROOT,
    "aegis_security_log.json"
)

# Uygulama oturumunun başlangıç zamanı.
SESSION_STARTED_AT = datetime.now()


class SecurityHistory:

    def __init__(
        self,
        file_path=HISTORY_FILE,
        logger_path=LOGGER_FILE
    ):
        self.file_path = file_path
        self.logger_path = logger_path
        self.session_started_at = SESSION_STARTED_AT
        self.records = []

        self.load()

    # --------------------------------------------------
    # JSON HELPERS
    # --------------------------------------------------

    @staticmethod
    def _read_json(path):

        if not os.path.exists(path):
            return []

        try:
            with open(path, "r", encoding="utf-8") as file:
                data = json.load(file)

            return data if isinstance(data, list) else []

        except (OSError, json.JSONDecodeError):
            return []

    @staticmethod
    def _write_json(path, data):

        directory = os.path.dirname(path)

        if directory:
            os.makedirs(directory, exist_ok=True)

        temporary_file = path + ".tmp"

        try:
            with open(
                temporary_file,
                "w",
                encoding="utf-8"
            ) as file:

                json.dump(
                    data,
                    file,
                    indent=4,
                    ensure_ascii=False,
                    default=str
                )

            os.replace(temporary_file, path)

        except Exception:
            if os.path.exists(temporary_file):
                try:
                    os.remove(temporary_file)
                except OSError:
                    pass

            raise

    @staticmethod
    def _safe_int(value, default=0):

        try:
            return int(value)
        except (ValueError, TypeError, OverflowError):
            return default

    @staticmethod
    def _parse_timestamp(value):

        if not value:
            return None

        try:
            parsed = datetime.fromisoformat(
                str(value).replace("Z", "+00:00")
            )

            if parsed.tzinfo is not None:
                parsed = parsed.astimezone().replace(
                    tzinfo=None
                )

            return parsed

        except (ValueError, TypeError):
            return None

    # --------------------------------------------------
    # LOAD HISTORY
    # --------------------------------------------------

    def load(self):

        legacy_records = self._read_json(
            self.file_path
        )

        logger_records = self._read_json(
            self.logger_path
        )

        combined = []

        # LEGACY / VISION HISTORY

        for record in legacy_records:

            if not isinstance(record, dict):
                continue

            item = dict(record)

            item.setdefault(
                "record_source",
                "VISION_HISTORY"
            )

            combined.append(item)

        # CENTRAL SECURITY LOGGER

        for record in logger_records:

            if not isinstance(record, dict):
                continue

            details = record.get("details", {})

            if not isinstance(details, dict):
                details = {}

            # Logger payload'ında source ve module
            # details içinde de bulunabilir.
            source = (
                record.get("source")
                or details.get("source")
                or "UNKNOWN"
            )

            module = (
                record.get("module")
                or details.get("module")
                or "UNKNOWN"
            )

            combined.append({
                "timestamp": record.get(
                    "timestamp",
                    ""
                ),
                "event_type": record.get(
                    "event_type",
                    "UNKNOWN"
                ),
                "severity": record.get(
                    "severity",
                    "UNKNOWN"
                ),
                "source": source,
                "module": module,
                "details": details,
                "record_source": "CENTRAL_SECURITY_LOG"
            })

        # EN YENİ KAYIT EN ÜSTTE

        self.records = sorted(
            combined,
            key=lambda item: str(
                item.get("timestamp", "")
            ),
            reverse=True
        )

        return self.records

    # --------------------------------------------------
    # SAVE LEGACY HISTORY
    # --------------------------------------------------

    def save(self):

        # Merkezi logger kayıtları bu dosyaya
        # tekrar yazılmaz. Böylece kayıt çoğalması önlenir.

        legacy_records = [
            record
            for record in self.records
            if (
                isinstance(record, dict)
                and record.get("record_source")
                != "CENTRAL_SECURITY_LOG"
            )
        ]

        self._write_json(
            self.file_path,
            legacy_records
        )

        self.load()

    # --------------------------------------------------
    # ADD VISION / LEGACY RECORD
    # --------------------------------------------------

    def add_record(self, report):

        if not isinstance(report, dict):
            raise TypeError(
                "Security report must be a dictionary."
            )

        assembly = report.get("assembly", {})

        if not isinstance(assembly, dict):
            assembly = {}

        record = {
            "timestamp": datetime.now().isoformat(),
            "event_type": report.get(
                "event_type",
                "VISION_ANALYSIS"
            ),
            "severity": report.get(
                "severity",
                "UNKNOWN"
            ),
            "source": report.get(
                "source",
                "VISION"
            ),
            "file": report.get(
                "file",
                "Unknown"
            ),
            "risk_score": self._safe_int(
                report.get("risk_score", 0)
            ),
            "python_decision": report.get(
                "decision",
                "UNKNOWN"
            ),
            "assembly_decision": assembly.get(
                "decision_name",
                assembly.get(
                    "decision",
                    "UNKNOWN"
                )
            ),
            "feature_mask": self._safe_int(
                assembly.get("feature_mask", 0)
            ),
            "evidence": report.get(
                "evidence",
                []
            ),
            "report": report,
            "record_source": "VISION_HISTORY"
        }

        legacy_records = self._read_json(
            self.file_path
        )

        legacy_records.append(record)

        self._write_json(
            self.file_path,
            legacy_records
        )

        self.load()

        return record

    # --------------------------------------------------
    # QUERY METHODS
    # --------------------------------------------------

    def get_all(self):

        self.load()

        return list(self.records)

    def get_current_session(self):

        self.load()

        current = []

        for record in self.records:

            timestamp = self._parse_timestamp(
                record.get("timestamp")
            )

            if (
                timestamp is not None
                and timestamp >= self.session_started_at
            ):
                current.append(record)

        return current

    def get_previous_sessions(self):

        self.load()

        previous = []

        for record in self.records:

            timestamp = self._parse_timestamp(
                record.get("timestamp")
            )

            if (
                timestamp is None
                or timestamp < self.session_started_at
            ):
                previous.append(record)

        return previous

    def get_recent(self, limit=20):

        self.load()

        limit = max(
            0,
            self._safe_int(limit, 20)
        )

        return self.records[:limit]

    # --------------------------------------------------
    # STATISTICS
    # --------------------------------------------------

    def get_statistics(self):

        self.load()

        normal = 0
        warning = 0
        critical = 0

        for item in self.records:

            severity = str(
                item.get("severity", "")
            ).upper()

            decision = str(
                item.get(
                    "python_decision",
                    item.get("decision", "")
                )
            ).upper()

            if (
                severity == "NORMAL"
                or decision in ("LOW RISK", "NORMAL")
            ):
                normal += 1

            elif (
                severity == "WARNING"
                or decision in ("SUSPICIOUS", "WARNING")
            ):
                warning += 1

            elif (
                severity == "CRITICAL"
                or decision == "CRITICAL"
            ):
                critical += 1

        return {
            "total": len(self.records),
            "normal": normal,
            "warning": warning,
            "critical": critical
        }

    # --------------------------------------------------
    # SEARCH
    # --------------------------------------------------

    def search(self, query):

        self.load()

        query = str(query).strip().lower()

        if not query:
            return self.get_all()

        results = []

        for record in self.records:

            searchable = json.dumps(
                record,
                ensure_ascii=False,
                default=str
            ).lower()

            if query in searchable:
                results.append(record)

        return results

    # --------------------------------------------------
    # CLEAR LEGACY HISTORY
    # --------------------------------------------------

    def clear(self):

        # Yalnızca eski Vision geçmişi temizlenir.
        # Merkezi güvenlik günlüğüne dokunulmaz.

        self._write_json(
            self.file_path,
            []
        )

        self.load()

    # --------------------------------------------------
    # CENTRAL LOGGER STATUS
    # --------------------------------------------------

    def get_logger_status(self):

        exists = os.path.exists(
            self.logger_path
        )

        records = self._read_json(
            self.logger_path
        )

        return {
            "connected": exists,
            "logger_file": self.logger_path,
            "record_count": len(records),
            "last_event": (
                records[-1]
                if records
                else None
            )
        }
