
import os
import sys
import json
import tempfile
import threading
import time

from datetime import datetime
from contextlib import contextmanager


# ============================================================
# AEGIS AI - SECURITY LOGGER
# Thread-safe + Process-safe JSON logging
# Persistent + Live Console Output
# ============================================================

_LOGGER_LOCK = threading.RLock()


class SecurityLogger:

    """
    AEGIS AI - Persistent Security Event Logger

    Features:
    - Persistent JSON event storage
    - LIVE / LAB source separation
    - NORMAL / WARNING / CRITICAL severity
    - Atomic file replacement
    - Thread-level synchronization
    - Process-level file locking
    - Windows PermissionError retry
    - Controller compatibility
    - Live PowerShell console output
    """

    def __init__(self, file_path="aegis_security_log.json"):

        self.file_path = os.path.abspath(file_path)
        self.logs = []

        directory = os.path.dirname(self.file_path)
        os.makedirs(directory, exist_ok=True)

        self.lock_file_path = self.file_path + ".lock"

        self.load()

    # ========================================================
    # CROSS-PROCESS FILE LOCK
    # ========================================================

    @contextmanager
    def _process_file_lock(self):

        lock_file = open(
            self.lock_file_path,
            "a+b"
        )

        locked = False

        try:

            if os.name == "nt":

                import msvcrt

                lock_file.seek(0)

                if os.path.getsize(self.lock_file_path) == 0:
                    lock_file.write(b"\0")
                    lock_file.flush()

                lock_file.seek(0)

                while True:

                    try:

                        msvcrt.locking(
                            lock_file.fileno(),
                            msvcrt.LK_LOCK,
                            1
                        )

                        locked = True
                        break

                    except OSError:
                        time.sleep(0.05)

            else:

                import fcntl

                fcntl.flock(
                    lock_file.fileno(),
                    fcntl.LOCK_EX
                )

                locked = True

            yield

        finally:

            if locked:

                try:

                    if os.name == "nt":

                        import msvcrt

                        lock_file.seek(0)

                        msvcrt.locking(
                            lock_file.fileno(),
                            msvcrt.LK_UNLCK,
                            1
                        )

                    else:

                        import fcntl

                        fcntl.flock(
                            lock_file.fileno(),
                            fcntl.LOCK_UN
                        )

                except OSError:
                    pass

            lock_file.close()

    # ========================================================
    # VALIDATION
    # ========================================================

    @staticmethod
    def _safe_dict(value):

        return value if isinstance(value, dict) else {}

    @staticmethod
    def _normalize_severity(value):

        severity = str(value).upper().strip()

        aliases = {
            "SAFE": "NORMAL",
            "LOW": "NORMAL",
            "MEDIUM": "WARNING",
            "HIGH": "WARNING",
            "DANGEROUS": "CRITICAL",
            "THREAT": "CRITICAL",
        }

        severity = aliases.get(
            severity,
            severity
        )

        if severity not in (
            "NORMAL",
            "WARNING",
            "CRITICAL",
            "UNKNOWN"
        ):
            return "UNKNOWN"

        return severity

    @staticmethod
    def _extract_severity(report):

        report = SecurityLogger._safe_dict(report)

        decision = report.get(
            "decision",
            report.get(
                "decision_name",
                report.get("status", "UNKNOWN")
            )
        )

        if isinstance(decision, dict):

            decision = decision.get(
                "decision_name",
                decision.get("status", "UNKNOWN")
            )

        return SecurityLogger._normalize_severity(
            decision
        )

    @staticmethod
    def _normalize_source(value):

        source = str(value).upper().strip()

        if source not in (
            "LIVE",
            "LAB",
            "VISION",
            "INTEGRATED"
        ):
            return "UNKNOWN"

        return source

    # ========================================================
    # LIVE CONSOLE OUTPUT
    # ========================================================

    def _print_live_event(self, record):

        timestamp = record.get("timestamp", "")
        event_type = record.get("event_type", "EVENT")
        severity = record.get("severity", "UNKNOWN")
        source = record.get("source", "UNKNOWN")
        details = record.get("details", {})

        if isinstance(details, dict):

            message = (
                details.get("message")
                or details.get("description")
                or details.get("action")
                or ""
            )

            module = details.get(
                "module",
                source
            )

        else:

            message = str(details)
            module = source

        line = (
            f"[{timestamp}] "
            f"[{module}] "
            f"[{source}] "
            f"[{severity}] "
            f"{event_type}"
        )

        if message:
            line += f" | {message}"

        with _LOGGER_LOCK:

            print(
                line,
                file=sys.stdout,
                flush=True
            )

    # ========================================================
    # READ FILE
    # ========================================================

    def _read_file(self):

        if not os.path.exists(self.file_path):
            return []

        try:

            with open(
                self.file_path,
                "r",
                encoding="utf-8"
            ) as file:

                data = json.load(file)

            if isinstance(data, list):

                return [
                    item
                    for item in data
                    if isinstance(item, dict)
                ]

            return []

        except (OSError, json.JSONDecodeError):

            return []

    def load(self):

        with _LOGGER_LOCK:

            with self._process_file_lock():

                self.logs = self._read_file()

                return list(self.logs)

    # ========================================================
    # ATOMIC SAVE
    # ========================================================

    def _save_locked(self):

        directory = os.path.dirname(
            self.file_path
        )

        os.makedirs(directory, exist_ok=True)

        temporary_path = None

        try:

            file_descriptor, temporary_path = (
                tempfile.mkstemp(
                    prefix="aegis_security_log_",
                    suffix=".tmp",
                    dir=directory
                )
            )

            with os.fdopen(
                file_descriptor,
                "w",
                encoding="utf-8"
            ) as file:

                json.dump(
                    self.logs,
                    file,
                    indent=4,
                    ensure_ascii=False,
                    default=str
                )

                file.flush()

                os.fsync(file.fileno())

            last_error = None

            for attempt in range(10):

                try:

                    os.replace(
                        temporary_path,
                        self.file_path
                    )

                    temporary_path = None

                    return True

                except PermissionError as error:

                    last_error = error

                    time.sleep(
                        0.15 * (attempt + 1)
                    )

            if last_error is not None:
                raise last_error

            return False

        finally:

            if (
                temporary_path
                and os.path.exists(temporary_path)
            ):

                try:
                    os.remove(temporary_path)

                except OSError:
                    pass

    def save(self):

        with _LOGGER_LOCK:

            with self._process_file_lock():

                disk_logs = self._read_file()

                if disk_logs:
                    self.logs = disk_logs

                return self._save_locked()

    # ========================================================
    # EVENT LOGGING
    # ========================================================

    def log_event(
        self,
        event_type,
        severity=None,
        details=None
    ):

        if isinstance(event_type, dict):

            report = event_type

            details = report

            event_type = report.get(
                "event_type",
                "SECURITY_ANALYSIS"
            )

            severity = self._extract_severity(
                report
            )

        if details is None:
            details = {}

        if not isinstance(
            details,
            (dict, list, str, int, float, bool)
        ):
            details = str(details)

        if severity is None:
            severity = "UNKNOWN"

        source = "UNKNOWN"

        if isinstance(details, dict):

            source = self._normalize_source(
                details.get(
                    "analysis_source",
                    details.get(
                        "capture_source",
                        details.get("source", "UNKNOWN")
                    )
                )
            )

        record = {
            "timestamp": datetime.now().isoformat(
                timespec="seconds"
            ),

            "event_type": str(event_type),

            "severity": self._normalize_severity(
                severity
            ),

            "source": source,

            "details": details
        }

        with _LOGGER_LOCK:

            with self._process_file_lock():

                self.logs = self._read_file()

                self.logs.append(record)

                self._save_locked()

        # Live terminal output
        self._print_live_event(record)

        return record

    # ========================================================
    # ANALYSIS LOGGING
    # ========================================================

    def log_analysis(self, report):

        report = self._safe_dict(report)

        source = self._normalize_source(
            report.get(
                "analysis_source",
                report.get(
                    "capture_source",
                    report.get("source", "UNKNOWN")
                )
            )
        )

        details = dict(report)

        details["analysis_source"] = source

        return self.log_event(
            event_type="SECURITY_ANALYSIS",
            severity=self._extract_severity(report),
            details=details
        )

    # ========================================================
    # READ LOGS
    # ========================================================

    def get_logs(self, limit=100):

        limit = int(limit)

        if limit < 0:
            raise ValueError(
                "Limit cannot be negative."
            )

        with _LOGGER_LOCK:

            with self._process_file_lock():

                self.logs = self._read_file()

                if limit == 0:
                    return []

                return list(
                    reversed(self.logs[-limit:])
                )

    # ========================================================
    # SEARCH
    # ========================================================

    def search(
        self,
        severity=None,
        source=None,
        event_type=None
    ):

        with _LOGGER_LOCK:

            with self._process_file_lock():

                self.logs = self._read_file()

                results = list(self.logs)

                if severity:

                    severity = self._normalize_severity(
                        severity
                    )

                    results = [
                        item
                        for item in results
                        if item.get("severity") == severity
                    ]

                if source:

                    source = self._normalize_source(
                        source
                    )

                    results = [
                        item
                        for item in results
                        if item.get("source") == source
                    ]

                if event_type:

                    event_type = str(
                        event_type
                    ).lower()

                    results = [
                        item
                        for item in results
                        if event_type in str(
                            item.get("event_type", "")
                        ).lower()
                    ]

                return list(reversed(results))

    # ========================================================
    # STATISTICS
    # ========================================================

    def get_statistics(self):

        with _LOGGER_LOCK:

            with self._process_file_lock():

                self.logs = self._read_file()

                return {
                    "total": len(self.logs),

                    "normal": sum(
                        1 for item in self.logs
                        if item.get("severity") == "NORMAL"
                    ),

                    "warning": sum(
                        1 for item in self.logs
                        if item.get("severity") == "WARNING"
                    ),

                    "critical": sum(
                        1 for item in self.logs
                        if item.get("severity") == "CRITICAL"
                    ),

                    "live": sum(
                        1 for item in self.logs
                        if item.get("source") == "LIVE"
                    ),

                    "lab": sum(
                        1 for item in self.logs
                        if item.get("source") == "LAB"
                    ),

                    "unknown": sum(
                        1 for item in self.logs
                        if item.get("source") == "UNKNOWN"
                    ),
                }

    # ========================================================
    # CLEAR
    # ========================================================

    def clear(self):

        with _LOGGER_LOCK:

            with self._process_file_lock():

                self.logs = []

                return self._save_locked()


# ============================================================
# SELF TEST
# ============================================================

if __name__ == "__main__":

    logger = SecurityLogger(
        "aegis_security_test.json"
    )

    logger.clear()

    logger.log_event(
        "SYSTEM_TEST",
        "NORMAL",
        {
            "message": "SecurityLogger test successful",
            "module": "AEGIS AI",
            "analysis_source": "LAB"
        }
    )

    logger.log_event(
        {
            "event_type": "NETWORK_ANALYSIS",
            "decision": "WARNING",
            "analysis_source": "LIVE",
            "combined_risk": 65
        }
    )

    print("=" * 65)
    print("       AEGIS AI - SECURITY LOGGER")
    print("=" * 65)

    print("\nSTATISTICS:")
    print(logger.get_statistics())

    print("\nRECENT LOGS:")
    print(json.dumps(
        logger.get_logs(5),
        indent=4,
        ensure_ascii=False
    ))

    print("\nFILE:")
    print(logger.file_path)

    print("\nLOGGER TEST COMPLETED.")
    print("=" * 65)
