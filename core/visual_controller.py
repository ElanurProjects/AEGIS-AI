
import os
import threading
from copy import deepcopy
from datetime import datetime, timezone

from ai_engine.vision_engine import AegisVisionEngine
from ai_engine.assembly_bridge import run_visual_assembly

from core.security_logger import SecurityLogger
from core.system_monitor import AegisSystemMonitor


class AegisVisualController:

    def __init__(
        self,
        vision_engine=None,
        monitor=None,
        security_logger=None,
    ):
        self.lock = threading.RLock()

        self.vision_engine = (
            vision_engine
            if vision_engine is not None
            else AegisVisionEngine()
        )

        self.monitor = (
            monitor
            if monitor is not None
            else AegisSystemMonitor()
        )

        self.security_logger = (
            security_logger
            if security_logger is not None
            else SecurityLogger()
        )

        self.total_scans = 0
        self.successful_scans = 0
        self.failed_scans = 0

        self.low_events = 0
        self.medium_events = 0
        self.high_events = 0
        self.critical_events = 0

        self.assembly_executions = 0
        self.assembly_failures = 0

        self.history = []
        self.last_report = None
        self.last_error = None

    # ========================================================
    # HELPERS
    # ========================================================

    @staticmethod
    def _safe_dict(value):
        if isinstance(value, dict):
            return deepcopy(value)
        return {}

    @staticmethod
    def _safe_int(value, default=0):
        try:
            return int(float(value))
        except (TypeError, ValueError, OverflowError):
            return default

    @staticmethod
    def _safe_list(value):
        if isinstance(value, list):
            return deepcopy(value)

        if isinstance(value, tuple):
            return list(value)

        return []

    @staticmethod
    def _normalize_decision(value):

        if value is None:
            return "UNKNOWN"

        value = str(value).upper().strip()

        aliases = {
            "SAFE": "LOW",
            "NORMAL": "LOW",
            "LOW RISK": "LOW",
            "WARNING": "MEDIUM",
            "SUSPICIOUS": "HIGH",
            "DANGEROUS": "CRITICAL",
            "THREAT": "HIGH",
        }

        return aliases.get(value, value)

    @staticmethod
    def _extract_indicator(report, keys):

        for key in keys:

            value = report.get(key)

            if value is None:
                continue

            if isinstance(value, bool):
                return int(value)

            if isinstance(value, (int, float)):
                return int(value != 0)

            if isinstance(value, str):

                normalized = value.strip().lower()

                if normalized in (
                    "true",
                    "yes",
                    "detected",
                    "suspicious",
                    "high",
                    "critical",
                    "risk",
                ):
                    return 1

        return 0

    # ========================================================
    # VISUAL INDICATORS
    # ========================================================

    def extract_visual_indicators(self, report):

        report = self._safe_dict(report)

        evidence = self._safe_dict(
            report.get("evidence")
        )

        metadata = self._safe_dict(
            report.get("metadata")
        )

        url_results = self._safe_list(
            report.get("url_analysis")
        )

        qr_results = self._safe_list(
            report.get("qr_results")
        )

        phishing = self._extract_indicator(
            report,
            (
                "phishing_detected",
                "phishing_indicator",
                "phishing",
            )
        )

        if not phishing:
            phishing = self._extract_indicator(
                evidence,
                (
                    "phishing_detected",
                    "phishing_indicator",
                    "phishing",
                )
            )

        suspicious_url = self._extract_indicator(
            report,
            (
                "suspicious_url_detected",
                "suspicious_url_indicator",
                "suspicious_url",
                "url_risk",
            )
        )

        if not suspicious_url:
            suspicious_url = self._extract_indicator(
                evidence,
                (
                    "suspicious_url_detected",
                    "suspicious_url_indicator",
                    "suspicious_url",
                )
            )

        # QR kodunun bulunması tek başına tehdit değildir.
        qr_risk = self._extract_indicator(
            report,
            (
                "qr_risk",
                "suspicious_qr",
                "malicious_qr",
                "qr_threat_detected",
            )
        )

        if not qr_risk:
            qr_risk = self._extract_indicator(
                evidence,
                (
                    "qr_risk",
                    "suspicious_qr",
                    "malicious_qr",
                )
            )

        metadata_risk = self._extract_indicator(
            report,
            (
                "metadata_risk",
                "metadata_anomaly",
                "suspicious_metadata",
            )
        )

        if not metadata_risk:
            metadata_risk = self._extract_indicator(
                metadata,
                (
                    "metadata_risk",
                    "metadata_anomaly",
                    "suspicious",
                )
            )

        if not suspicious_url:

            for item in url_results:

                if not isinstance(item, dict):
                    continue

                if (
                    item.get("suspicious") is True
                    or item.get("is_suspicious") is True
                    or item.get("malicious") is True
                ):
                    suspicious_url = 1
                    break

        if not qr_risk:

            for item in qr_results:

                if not isinstance(item, dict):
                    continue

                if (
                    item.get("suspicious") is True
                    or item.get("is_suspicious") is True
                    or item.get("malicious") is True
                ):
                    qr_risk = 1
                    break

        return {
            "phishing_indicator": int(bool(phishing)),
            "suspicious_url_indicator": int(bool(suspicious_url)),
            "qr_risk_indicator": int(bool(qr_risk)),
            "metadata_risk_indicator": int(bool(metadata_risk)),
        }

    # ========================================================
    # ASSEMBLY VISUAL PIPELINE
    # ========================================================

    def execute_visual_assembly(self, report):

        # Vision engine Assembly'yi çalıştırdıysa tekrar çağırma.
        existing = report.get("assembly")

        if (
            isinstance(existing, dict)
            and existing.get("available") is True
        ):

            feature_mask = self._safe_int(
                existing.get("feature_mask"),
                -1
            )

            decision = self._safe_int(
                existing.get("decision"),
                -1
            )

            if (
                0 <= feature_mask <= 15
                and decision in (0, 1, 2)
            ):
                self.assembly_executions += 1

                result = deepcopy(existing)

                result["assembly_executed"] = True

                return result

        indicators = self.extract_visual_indicators(report)

        try:

            result = run_visual_assembly(
                indicators["phishing_indicator"],
                indicators["suspicious_url_indicator"],
                indicators["qr_risk_indicator"],
                indicators["metadata_risk_indicator"],
            )

            if (
                not isinstance(result, dict)
                or result.get("available") is not True
            ):

                self.assembly_failures += 1

                return {
                    "available": False,
                    "assembly_executed": False,
                    "engine": "ASSEMBLY UNAVAILABLE",
                    "error": (
                        result.get(
                            "error",
                            "Assembly visual pipeline unavailable."
                        )
                        if isinstance(result, dict)
                        else "Invalid Assembly result."
                    ),
                    "feature_mask": None,
                    "decision": -1,
                    "decision_name": "ASSEMBLY_UNAVAILABLE",
                    "indicators": indicators,
                }

            feature_mask = self._safe_int(
                result.get("feature_mask"),
                -1
            )

            decision = self._safe_int(
                result.get("decision"),
                -1
            )

            if not 0 <= feature_mask <= 15:
                raise ValueError(
                    "Invalid visual Assembly feature mask."
                )

            if decision not in (0, 1, 2):
                raise ValueError(
                    "Invalid visual Assembly decision."
                )

            self.assembly_executions += 1

            result = deepcopy(result)

            result.update({
                "available": True,
                "assembly_executed": True,
                "feature_mask": feature_mask,
                "decision": decision,
                "decision_name": {
                    0: "NORMAL",
                    1: "WARNING",
                    2: "CRITICAL",
                }[decision],
                "indicators": indicators,
            })

            return result

        except Exception as error:

            self.assembly_failures += 1

            return {
                "available": False,
                "assembly_executed": False,
                "engine": "ASSEMBLY UNAVAILABLE",
                "error": str(error),
                "feature_mask": None,
                "decision": -1,
                "decision_name": "ASSEMBLY_UNAVAILABLE",
                "indicators": indicators,
            }

    # ========================================================
    # VISION ENGINE
    # ========================================================

    def _run_vision_engine(self, image_path):

        if not os.path.isfile(image_path):
            raise FileNotFoundError(
                f"Image file not found: {image_path}"
            )

        method_names = (
            "analyze_image",
            "analyze",
            "process_image",
            "scan_image",
        )

        for method_name in method_names:

            method = getattr(
                self.vision_engine,
                method_name,
                None
            )

            if callable(method):

                result = method(image_path)

                if not isinstance(result, dict):
                    raise RuntimeError(
                        "Vision engine returned an invalid report."
                    )

                return deepcopy(result)

        raise AttributeError(
            "AegisVisionEngine has no supported image analysis method."
        )

    # ========================================================
    # FINAL DECISION
    # ========================================================

    def _calculate_final_decision(
        self,
        vision_report,
        assembly,
    ):

        vision_decision = self._normalize_decision(
            vision_report.get(
                "decision",
                vision_report.get(
                    "risk_level",
                    vision_report.get("severity", "UNKNOWN")
                )
            )
        )

        vision_score = self._safe_int(
            vision_report.get(
                "risk_score",
                vision_report.get("combined_risk", 0)
            )
        )

        assembly_decision = -1

        if assembly.get("available") is True:
            assembly_decision = self._safe_int(
                assembly.get("decision"),
                -1
            )

        if (
            assembly_decision == 2
            or vision_decision == "CRITICAL"
            or vision_score >= 85
        ):
            return "CRITICAL"

        if (
            assembly_decision == 1
            or vision_decision in ("HIGH", "MEDIUM")
            or vision_score >= 30
        ):
            return "WARNING"

        if vision_decision in ("LOW", "NORMAL", "SAFE"):
            return "NORMAL"

        if assembly_decision == 0:
            return "NORMAL"

        return "UNKNOWN"

    # ========================================================
    # ARCHITECTURE INTEGRATION
    # ========================================================

    def update_architecture(self, report):

        try:

            self.monitor.process_visual_result(report)

            return self.monitor.get_status()

        except Exception as error:

            return {
                "available": False,
                "error": str(error),
            }

    # ========================================================
    # SECURITY LOGGING
    # ========================================================

    def save_security_event(self, report):

        try:
            self.security_logger.log_analysis(report)

        except Exception as error:

            self.last_error = (
                f"Visual security logging error: {error}"
            )

    # ========================================================
    # MAIN IMAGE ANALYSIS
    # ========================================================

    def analyze_image(self, image_path):

        with self.lock:

            image_path = os.path.abspath(
                os.path.expanduser(str(image_path))
            )

            self.total_scans += 1

            try:

                # 1. OCR and computer vision.
                vision_report = self._run_vision_engine(
                    image_path
                )

                # 2. Reuse Assembly result from vision engine.
                # If it is unavailable, attempt one controlled call.
                assembly = self.execute_visual_assembly(
                    vision_report
                )

                indicators = self.extract_visual_indicators(
                    vision_report
                )

                # 3. Final decision.
                decision = self._calculate_final_decision(
                    vision_report,
                    assembly
                )

                risk_score = self._safe_int(
                    vision_report.get(
                        "risk_score",
                        vision_report.get("combined_risk", 0)
                    )
                )

                report = deepcopy(vision_report)

                report.update({
                    "timestamp": report.get(
                        "timestamp",
                        datetime.now(
                            timezone.utc
                        ).astimezone().isoformat()
                    ),

                    "source": "VISION",
                    "analysis_source": "VISION",

                    "image_path": image_path,

                    "assembly": assembly,

                    "assembly_available": (
                        assembly.get("available") is True
                    ),

                    "visual_indicators": indicators,

                    "decision": decision,
                    "decision_name": decision,

                    "is_threat": decision in (
                        "WARNING",
                        "CRITICAL"
                    ),

                    "risk_score": risk_score,

                    "vision_engine_available": True,
                })

                # 4. Architecture monitor.
                architecture = self.update_architecture(
                    report
                )

                report["architecture"] = architecture

                # 5. Evidence.
                evidence = self._safe_dict(
                    report.get("evidence")
                )

                evidence.update({
                    **indicators,

                    "assembly_feature_mask": (
                        assembly.get("feature_mask")
                        if assembly.get("available") is True
                        else None
                    ),

                    "assembly_decision": (
                        assembly.get("decision_name")
                        if assembly.get("available") is True
                        else "UNAVAILABLE"
                    ),

                    "final_decision": decision,
                })

                report["evidence"] = evidence

                # 6. Statistics.
                self.successful_scans += 1

                if decision == "NORMAL":
                    self.low_events += 1

                elif decision == "WARNING":
                    self.medium_events += 1

                elif decision == "CRITICAL":
                    self.critical_events += 1

                self.last_report = deepcopy(report)

                self.history.append(
                    deepcopy(report)
                )

                if len(self.history) > 500:
                    self.history = self.history[-500:]

                # 7. Persistent logging.
                self.save_security_event(report)

                return report

            except Exception as error:

                self.failed_scans += 1
                self.last_error = str(error)

                raise

    # ========================================================
    # COMPATIBILITY METHODS
    # ========================================================

    def analyze(self, image_path):
        return self.analyze_image(image_path)

    def process_image(self, image_path):
        return self.analyze_image(image_path)

    def scan_image(self, image_path):
        return self.analyze_image(image_path)

    # ========================================================
    # HISTORY
    # ========================================================

    def get_history(self, limit=None):

        with self.lock:

            records = deepcopy(self.history)

            if limit is not None:

                try:
                    limit = max(0, int(limit))
                except (TypeError, ValueError):
                    limit = 0

                if limit == 0:
                    return []

                records = records[-limit:]

            return list(reversed(records))

    def get_last_report(self):

        with self.lock:
            return deepcopy(self.last_report)

    # ========================================================
    # STATISTICS
    # ========================================================

    def get_statistics(self):

        with self.lock:

            total_assembly = (
                self.assembly_executions
                + self.assembly_failures
            )

            return {
                "total_scans": self.total_scans,
                "successful_scans": self.successful_scans,
                "failed_scans": self.failed_scans,

                "low_events": self.low_events,
                "medium_events": self.medium_events,
                "high_events": self.high_events,
                "critical_events": self.critical_events,

                "assembly_executions": self.assembly_executions,
                "assembly_failures": self.assembly_failures,

                "assembly_success_rate": round(
                    (
                        self.assembly_executions
                        / max(1, total_assembly)
                    ) * 100,
                    2
                ),

                "history_size": len(self.history),
                "last_error": self.last_error,
            }

    # ========================================================
    # RESET
    # ========================================================

    def reset_statistics(self):

        with self.lock:

            self.total_scans = 0
            self.successful_scans = 0
            self.failed_scans = 0

            self.low_events = 0
            self.medium_events = 0
            self.high_events = 0
            self.critical_events = 0

            self.assembly_executions = 0
            self.assembly_failures = 0

            self.history.clear()
            self.last_report = None
            self.last_error = None
