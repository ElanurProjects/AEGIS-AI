
import hashlib
import json
import re
import threading

from pathlib import Path

from core.security_intelligence import SecurityIntelligence
from core.packet_analyzer import AegisPacketAnalyzer
from core.ocr_security_service import OCRSecurityService


class SecurityLab:

    def __init__(self, logger):
        self.logger = logger

        self.intelligence = SecurityIntelligence(logger)
        self.packet_analyzer = AegisPacketAnalyzer()
        self.ocr = None

        self._lock = threading.RLock()

        self.base_dir = Path(__file__).resolve().parent.parent
        self.data_dir = self.base_dir / "data"
        self.baseline_file = (
            self.data_dir / "security_integrity_baselines.json"
        )

        self.integrity_baselines = {}
        self.baseline_load_error = None

        self.data_dir.mkdir(parents=True, exist_ok=True)
        self._load_integrity_baselines()

        self._log(
            "SECURITY_LAB_INITIALIZED",
            "NORMAL",
            {
                "message": "Security modules ready",
                "integrity_baselines": len(self.integrity_baselines)
            }
        )

    # ==================================================
    # CENTRAL SECURITY LOGGER
    # ==================================================

    def _log(self, event_type, severity, details):
        return self.logger.log_event(
            event_type=event_type,
            severity=severity,
            details={
                "module": "SECURITY_LAB",
                "analysis_source": "LAB",
                **details
            }
        )

    # ==================================================
    # NETWORK SECURITY
    # ==================================================

    def analyze_packet(self, packet):
        normalized = dict(packet)

        normalized.setdefault(
            "src_ip", normalized.get("source_ip", "unknown")
        )
        normalized.setdefault(
            "dst_ip", normalized.get("destination_ip", "unknown")
        )
        normalized.setdefault(
            "dst_port", normalized.get("destination_port", 0)
        )
        normalized.setdefault(
            "size", normalized.get("packet_size", 0)
        )
        normalized.setdefault("analysis_source", "LAB")

        features = self.packet_analyzer.analyze({
            "source_ip": normalized["src_ip"],
            "protocol": normalized.get("protocol", "UNKNOWN"),
            "packet_size": normalized["size"],
            "destination_port": normalized["dst_port"],
            "analysis_source": normalized["analysis_source"],
            "tcp_flags": normalized.get("tcp_flags", "")
        })

        result = self.intelligence.analyze_packet(normalized)

        feature_values = features.get("features", {})
        result["features"] = feature_values
        result["feature_explanations"] = features.get(
            "feature_explanations", {}
        )

        def safe_uint(value):
            try:
                return max(0, int(value))
            except (TypeError, ValueError, OverflowError):
                return 0

        # Preserve explicitly supplied traffic metrics.
        # Otherwise use the packet analyzer's measured values.
        assembly_inputs = {
            "packet_size": safe_uint(normalized.get("size", 0)),
            "packet_rate": safe_uint(
                normalized.get(
                    "packet_rate",
                    feature_values.get("packet_rate", 0)
                )
            ),
            "failed_connections": safe_uint(
                normalized.get(
                    "failed_connections",
                    feature_values.get("failed_connections", 0)
                )
            ),
            "unusual_port": safe_uint(
                normalized.get(
                    "unusual_port",
                    feature_values.get("unusual_port", 0)
                )
            )
        ,
            "packet_feature_mask": safe_uint(
                feature_values.get("assembly_feature_mask", 0)
            )}

        try:
            from ai_engine.assembly_bridge import run_assembly_pipeline

            assembly_result = run_assembly_pipeline(
                assembly_inputs["packet_size"],
                assembly_inputs["packet_rate"],
                assembly_inputs["failed_connections"],
                assembly_inputs["unusual_port"]
            )

        except Exception as error:
            assembly_result = {
                "available": False,
                "executed": False,
                "engine": "ASSEMBLY INTEGRATION ERROR",
                "error": str(error),
                "feature_mask": None,
                "decision": -1,
                "decision_name": "UNAVAILABLE",
                "risk_score": None,
                "risk_source": "UNAVAILABLE",
                "registers": {}
            }

        assembly_result["input_features"] = assembly_inputs
        assembly_result["packet_feature_mask"] = assembly_inputs[
            "packet_feature_mask"
        ]
        result["assembly_feature_mask"] = assembly_inputs[
            "packet_feature_mask"
        ]
        result["assembly"] = assembly_result

        if assembly_result.get("executed"):
            assembly_severity = {
                "NORMAL": "NORMAL",
                "WARNING": "WARNING",
                "CRITICAL": "CRITICAL"
            }.get(
                assembly_result.get("decision_name"),
                "WARNING"
            )

            self._log(
                "ASSEMBLY_PACKET_ANALYSIS",
                assembly_severity,
                {
                    "engine": assembly_result.get("engine"),
                    "risk_score": assembly_result.get("risk_score"),
                    "decision": assembly_result.get("decision_name"),
                    "feature_mask": assembly_result.get("feature_mask"),
                    "packet_feature_mask": assembly_result.get(
                        "packet_feature_mask"
                    ),
                    "packed_result": assembly_result.get("packed_result"),
                    "input_features": assembly_inputs,
                    "registers": assembly_result.get("registers"),
                    "verification": assembly_result.get("verification"),
                    "python_risk_score": result.get("risk_score"),
                    "python_severity": result.get("severity")
                }
            )
        else:
            self._log(
                "ASSEMBLY_PACKET_ANALYSIS_FAILED",
                "WARNING",
                {
                    "error": assembly_result.get("error"),
                    "input_features": assembly_inputs
                }
            )

        return result

    def _run_ocr_assembly(self, result):
        from ai_engine.assembly_bridge import run_visual_assembly
        from ai_engine.explainable_ai import build_explanation

        threat = result.get("threat_analysis", result)
        if not isinstance(threat, dict):
            threat = {}

        categories = threat.get("matched_categories", [])
        findings = threat.get("findings", [])
        urls = threat.get("detected_urls", [])

        evidence = (
            str(categories) + " " +
            str(findings) + " " +
            str(urls) + " " +
            str(result.get("extracted_text", ""))
        ).lower()

        phishing = int(any(x in evidence for x in (
            "phishing", "credential_theft", "financial_fraud"
        )))
        suspicious_url = int(
            "suspicious_url" in evidence or bool(urls)
        )
        qr_risk = int(any(x in evidence for x in (
            "qr_risk", "suspicious_qr", "malicious_qr"
        )))
        metadata_risk = int(any(x in evidence for x in (
            "metadata_risk", "suspicious_metadata",
            "metadata manipulation"
        )))

        assembly = run_visual_assembly(
            phishing, suspicious_url, qr_risk, metadata_risk
        )

        assembly["input_indicators"] = {
            "phishing": phishing,
            "suspicious_url": suspicious_url,
            "qr_risk": qr_risk,
            "metadata_risk": metadata_risk
        }
        result["assembly"] = assembly

        try:
            explanation = build_explanation(result)
            if not isinstance(explanation, dict):
                raise TypeError("build_explanation dictionary dondurmedi")

            explanation["available"] = True
            result["explainability"] = explanation

            level = str(threat.get("risk_level", "UNKNOWN")).upper()
            severity = (
                "CRITICAL" if level == "CRITICAL"
                else "WARNING" if level in ("HIGH", "MEDIUM")
                else "NORMAL"
            )

            self._log(
                "AI_EXPLANATION_GENERATED",
                severity,
                {
                    "summary": explanation.get("summary"),
                    "python_risk": threat.get("risk_score"),
                    "python_risk_level": level,
                    "assembly_decision": assembly.get("decision_name"),
                    "recommended_actions": explanation.get(
                        "recommended_actions", []
                    )
                }
            )
        except Exception as exc:
            result["explainability"] = {
                "available": False,
                "error": str(exc)
            }
            self._log(
                "AI_EXPLANATION_FAILED",
                "WARNING",
                {"error": str(exc)}
            )

        if assembly.get("executed"):
            severity = {
                "NORMAL": "NORMAL",
                "WARNING": "WARNING",
                "CRITICAL": "CRITICAL"
            }.get(assembly.get("decision_name"), "WARNING")

            self._log(
                "ASSEMBLY_OCR_ANALYSIS",
                severity,
                {
                    "engine": assembly.get("engine"),
                    "decision": assembly.get("decision_name"),
                    "feature_mask": assembly.get("feature_mask"),
                    "packed_result": assembly.get("packed_result"),
                    "registers": assembly.get("registers"),
                    "input_indicators": assembly["input_indicators"],
                    "python_risk": threat.get("risk_score"),
                    "python_risk_level": threat.get("risk_level")
                }
            )
        else:
            self._log(
                "ASSEMBLY_OCR_ANALYSIS_FAILED",
                "WARNING",
                {"error": assembly.get("error")}
            )

        return result

    def analyze_image(self, image_path, language="eng+tur"):
        if self.ocr is None:
            self.ocr = OCRSecurityService(
                event_callback=self._ocr_event
            )

        result = self.ocr.analyze_image(
            image_path,
            language=language
        )
        return self._run_ocr_assembly(result)

    def analyze_text(self, text):
        if self.ocr is None:
            self.ocr = OCRSecurityService(
                event_callback=self._ocr_event
            )

        result = self.ocr.analyze_text(text)

        if isinstance(result, dict):
            result.setdefault("extracted_text", text)
            return self._run_ocr_assembly(result)

        return result

    def _ocr_event(self, event):
        level = str(
            event.get("risk_level", "LOW")
        ).upper()

        severity = {
            "HIGH": "CRITICAL",
            "CRITICAL": "CRITICAL",
            "MEDIUM": "WARNING",
            "WARNING": "WARNING"
        }.get(level, "NORMAL")

        self._log(
            "OCR_SECURITY_THREAT",
            severity,
            event
        )

    # ==================================================
    # SHA-256
    # ==================================================

    def calculate_sha256(self, filepath):
        path = Path(filepath)

        if not path.is_file():
            raise FileNotFoundError(str(path))

        digest = hashlib.sha256()

        with path.open("rb") as file:
            for chunk in iter(
                lambda: file.read(1024 * 1024), b""
            ):
                digest.update(chunk)

        return digest.hexdigest()

    # ==================================================
    # PERSISTENT BASELINE STORAGE
    # ==================================================

    def _load_integrity_baselines(self):
        """
        Load SHA-256 baselines from persistent JSON storage.
        """

        with self._lock:

            if not self.baseline_file.exists():
                self.integrity_baselines = {}
                return

            try:
                with self.baseline_file.open(
                    "r",
                    encoding="utf-8"
                ) as file:
                    data = json.load(file)

                if not isinstance(data, dict):
                    raise ValueError(
                        "Baseline JSON must contain an object."
                    )

                stored = data.get("baselines", {})

                if not isinstance(stored, dict):
                    raise ValueError(
                        "Invalid baseline collection."
                    )

                valid_baselines = {}

                for filepath, digest in stored.items():

                    if not isinstance(filepath, str):
                        continue

                    if not isinstance(digest, str):
                        continue

                    if not re.fullmatch(
                        r"[a-fA-F0-9]{64}",
                        digest
                    ):
                        continue

                    valid_baselines[str(
                        Path(filepath).resolve()
                    )] = digest.lower()

                self.integrity_baselines = valid_baselines
                self.baseline_load_error = None

            except (OSError, json.JSONDecodeError, ValueError) as exc:
                self.integrity_baselines = {}
                self.baseline_load_error = str(exc)

                self._log(
                    "INTEGRITY_BASELINE_LOAD_FAILED",
                    "WARNING",
                    {
                        "file": str(self.baseline_file),
                        "error": str(exc)
                    }
                )

    def _save_integrity_baselines(self):
        """
        Atomically persist all baseline hashes.
        """

        with self._lock:

            self.data_dir.mkdir(
                parents=True,
                exist_ok=True
            )

            payload = {
                "format": "AEGIS_SHA256_BASELINES",
                "version": 1,
                "baselines": self.integrity_baselines
            }

            temporary_file = self.baseline_file.with_suffix(
                ".json.tmp"
            )

            try:
                with temporary_file.open(
                    "w",
                    encoding="utf-8"
                ) as file:

                    json.dump(
                        payload,
                        file,
                        indent=4,
                        ensure_ascii=False
                    )

                    file.flush()

                temporary_file.replace(self.baseline_file)

            except Exception:
                try:
                    if temporary_file.exists():
                        temporary_file.unlink()
                except OSError:
                    pass

                raise

    # ==================================================
    # CREATE BASELINE
    # ==================================================

    def create_integrity_baseline(self, filepath):
        path = str(Path(filepath).resolve())

        digest = self.calculate_sha256(path)

        with self._lock:

            previous = self.integrity_baselines.get(path)

            self.integrity_baselines[path] = digest

            try:
                self._save_integrity_baselines()

            except Exception:
                if previous is None:
                    self.integrity_baselines.pop(path, None)
                else:
                    self.integrity_baselines[path] = previous

                raise

        self._log(
            "FILE_INTEGRITY_BASELINE_CREATED",
            "NORMAL",
            {
                "file": path,
                "sha256": digest,
                "storage": str(self.baseline_file)
            }
        )

        return {
            "file": path,
            "sha256": digest,
            "status": "BASELINE_CREATED",
            "persistent": True
        }

    # ==================================================
    # VERIFY FILE INTEGRITY
    # ==================================================

    def verify_integrity(self, filepath):
        path = str(Path(filepath).resolve())

        with self._lock:
            original = self.integrity_baselines.get(path)

        if original is None:
            raise ValueError(
                "No baseline found. Create a baseline first: "
                + path
            )

        current = self.calculate_sha256(path)

        intact = current == original

        severity = "NORMAL" if intact else "CRITICAL"

        self._log(
            "FILE_INTEGRITY_VERIFIED",
            severity,
            {
                "file": path,
                "original_sha256": original,
                "current_sha256": current,
                "intact": intact,
                "status": (
                    "INTEGRITY_OK"
                    if intact
                    else "FILE_MODIFIED"
                )
            }
        )

        return {
            "file": path,
            "intact": intact,
            "original_sha256": original,
            "current_sha256": current,
            "status": (
                "INTEGRITY_OK"
                if intact
                else "FILE_MODIFIED"
            )
        }

    # ==================================================
    # REMOVE BASELINE
    # ==================================================

    def remove_integrity_baseline(self, filepath):
        path = str(Path(filepath).resolve())

        with self._lock:

            if path not in self.integrity_baselines:
                return {
                    "file": path,
                    "removed": False,
                    "status": "BASELINE_NOT_FOUND"
                }

            previous = self.integrity_baselines.pop(path)

            try:
                self._save_integrity_baselines()

            except Exception:
                self.integrity_baselines[path] = previous
                raise

        self._log(
            "FILE_INTEGRITY_BASELINE_REMOVED",
            "WARNING",
            {"file": path}
        )

        return {
            "file": path,
            "removed": True,
            "status": "BASELINE_REMOVED"
        }

    # ==================================================
    # SECURITY STATUS
    # ==================================================

    def status(self):
        return {
            "module": "AEGIS SECURITY LAB",
            "available": True,

            "network": self.intelligence.summary(),

            "packet_analyzer": (
                self.packet_analyzer.get_statistics()
            ),

            "ocr_initialized": self.ocr is not None,

            "integrity_baselines": len(
                self.integrity_baselines
            ),

            "integrity_storage": {
                "file": str(self.baseline_file),
                "exists": self.baseline_file.exists(),
                "persistent": True,
                "load_error": self.baseline_load_error
            }
        }


