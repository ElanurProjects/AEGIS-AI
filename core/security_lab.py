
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
        self._aegis_threat_engine = None
        self._aegis_threat_engine_error = None
        self._initialize_aegis_threat_engine()
        self._initialize_uci_phishing_engine()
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
    # AEGIS UCI 30-FEATURE NASM MODEL
    # ==================================================

    def _initialize_uci_phishing_engine(self):
        self._uci_phishing_engine = None
        self._uci_phishing_engine_error = None
        self._uci_phishing_training_result = None

        try:
            from ai_engine.uci_phishing_bridge import UCIPhishingBridge

            self._uci_phishing_engine = UCIPhishingBridge()
            self._uci_phishing_training_result = (
                self._uci_phishing_engine.train_from_file()
            )
        except Exception as error:
            self._uci_phishing_engine = None
            self._uci_phishing_engine_error = (
                f"{type(error).__name__}: {error}"
            )

    def analyze_uci_phishing_features(self, features):
        """Analyze an explicit 30-value UCI feature vector using NASM."""
        if self._uci_phishing_engine is None:
            raise RuntimeError(
                "UCI phishing engine unavailable: "
                f"{self._uci_phishing_engine_error}"
            )

        result = self._uci_phishing_engine.predict(features)
        result["source"] = "UCI_30_FEATURE_VECTOR"
        result["model_training"] = self._uci_phishing_training_result
        return result

    def uci_phishing_engine_status(self):
        if self._uci_phishing_engine is None:
            return {
                "loaded": False,
                "error": self._uci_phishing_engine_error,
            }

        return self._uci_phishing_engine.status()


    # ==================================================
    # NETWORK SECURITY
    # ==================================================


    # ==================================================
    # AEGIS NASM THREAT ENGINE INTEGRATION
    # ==================================================

    def _initialize_aegis_threat_engine(self):
        from pathlib import Path

        self._aegis_threat_engine = None
        self._aegis_threat_engine_error = None
        self._aegis_training_load_error = None
        self._aegis_training_load_result = None
        self._aegis_training_data_path = None

        try:
            from ai_engine.threat_engine_bridge import ThreatEngineBridge

            self._aegis_threat_engine = ThreatEngineBridge()

            project_root = Path(__file__).resolve().parents[1]
            training_file = (
                project_root
                / "assembly"
                / "threat_engine_integration"
                / "training_data"
                / "labeled_records.jsonl"
            )
            self._aegis_training_data_path = str(training_file)

            if training_file.is_file():
                try:
                    self._aegis_training_load_result = (
                        self._aegis_threat_engine.load_training_file(
                            training_file
                        )
                    )
                except Exception as training_error:
                    self._aegis_training_load_error = (
                        f"{type(training_error).__name__}: "
                        f"{training_error}"
                    )

        except Exception as error:
            self._aegis_threat_engine = None
            self._aegis_threat_engine_error = (
                f"{type(error).__name__}: {error}"
            )

    @staticmethod

    def _aegis_feature_mask(flags):
        names = (
            "credential_request",
            "suspicious_url",
            "urgency_language",
            "malicious_payload",
            "abnormal_frequency",
            "unauthorized_access",
            "network_anomaly",
            "known_benign",
        )
        mask = 0
        for bit, name in enumerate(names):
            if flags.get(name) is True:
                mask |= 1 << bit
        return mask

    def _aegis_packet_feature_mask(self, packet, extracted):
        packet = packet if isinstance(packet, dict) else {}
        extracted = extracted if isinstance(extracted, dict) else {}

        def explicit_true(*keys):
            return any(
                packet.get(key) is True or extracted.get(key) is True
                for key in keys
            )

        flags = {
            "credential_request": explicit_true(
                "credential_request", "requests_credentials"
            ),
            "suspicious_url": explicit_true(
                "suspicious_url", "url_is_suspicious"
            ),
            "urgency_language": explicit_true(
                "urgency_language", "urgent_content"
            ),
            "malicious_payload": explicit_true(
                "malicious_payload", "payload_malicious"
            ),
            "abnormal_frequency": explicit_true(
                "abnormal_frequency", "packet_rate_anomaly",
                "high_packet_rate"
            ),
            "unauthorized_access": explicit_true(
                "unauthorized_access", "authentication_failed",
                "access_denied"
            ),
            "network_anomaly": explicit_true(
                "network_anomaly", "anomaly_detected"
            ),
            "known_benign": False,
        }

        for data in (packet, extracted):
            try:
                if int(data.get("failed_connections", 0) or 0) > 0:
                    flags["unauthorized_access"] = True
            except (TypeError, ValueError, OverflowError):
                pass

        return SecurityLab._aegis_feature_mask(flags)

    @staticmethod

    def _aegis_ocr_feature_mask(result):
        result = result if isinstance(result, dict) else {}
        threat = result.get("threat_analysis", result)
        if not isinstance(threat, dict):
            threat = {}

        text = " ".join(
            str(result.get(key, "") or "")
            for key in ("extracted_text", "text", "ocr_text")
        ).lower()

        categories = threat.get(
            "categories",
            threat.get("matched_categories", result.get(
                "categories", result.get("matched_categories", [])
            ))
        )
        findings = threat.get(
            "findings", result.get("findings", [])
        )
        urls = threat.get(
            "urls",
            threat.get("detected_urls", result.get(
                "urls", result.get("detected_urls", [])
            ))
        )

        if isinstance(categories, str):
            categories = [categories]
        if isinstance(findings, str):
            findings = [findings]
        if not isinstance(categories, (list, tuple, set)):
            categories = []
        if not isinstance(findings, (list, tuple, set)):
            findings = []

        category_text = " ".join(str(x) for x in categories).lower()
        finding_text = " ".join(str(x) for x in findings).lower()
        evidence = " ".join((text, category_text, finding_text))

        credential_terms = (
            "password", "passcode", "verify your account", "login",
            "sign in", "credentials", "parola", "\u015fifre",
            "hesap do\u011frula", "kimlik bilgileri"
        )
        urgency_terms = (
            "immediately", "urgent", "act now", "within 24 hours",
            "account suspended", "verify now", "hemen", "acil",
            "derhal", "son \u015fans"
        )
        malicious_terms = (
            "malicious payload", "malware", "ransomware",
            "trojan", "payload detected"
        )
        unauthorized_terms = (
            "unauthorized access", "access denied", "unauthorized login",
            "yetkisiz eri\u015fim", "izinsiz eri\u015fim"
        )

        suspicious_category = any(term in category_text for term in (
            "suspicious_url", "phishing", "malicious_url",
            "credential_theft", "financial_fraud"
        ))
        suspicious_finding = any(term in finding_text for term in (
            "suspicious_url", "malicious_url", "phishing_url"
        ))

        suspicious_urls = (
            threat.get("suspicious_urls", result.get("suspicious_urls", []))
        )
        if not isinstance(suspicious_urls, (list, tuple, set)):
            suspicious_urls = []

        url_risk = str(threat.get(
            "url_risk", result.get("url_risk", "")
        )).upper()

        flags = {
            "credential_request": (
                threat.get("credential_request") is True
                or result.get("credential_request") is True
                or any(term in evidence for term in credential_terms)
            ),
            "suspicious_url": (
                threat.get("suspicious_url") is True
                or result.get("suspicious_url") is True
                or bool(suspicious_urls)
                or suspicious_category
                or suspicious_finding
                or url_risk in ("HIGH", "CRITICAL")
            ),
            "urgency_language": (
                threat.get("urgency_language") is True
                or any(term in evidence for term in urgency_terms)
            ),
            "malicious_payload": (
                threat.get("malicious_payload") is True
                or any(term in evidence for term in malicious_terms)
            ),
            "abnormal_frequency": False,
            "unauthorized_access": (
                threat.get("unauthorized_access") is True
                or any(term in evidence for term in unauthorized_terms)
            ),
            "network_anomaly": threat.get("network_anomaly") is True,
            "known_benign": False,
        }

        # URL bulunmasi tek basina supheli oldugunu kanitlamaz.
        return SecurityLab._aegis_feature_mask(flags)


    def _attach_aegis_explainable_decision(self, result, source):
        if not isinstance(result, dict):
            return result

        payload = result.get("nasm_threat_engine")
        if not isinstance(payload, dict):
            return result

        try:
            from assembly.threat_engine_integration.explainable_ai.decision_engine import evaluate
            analysis_source = payload.get("source", source)
            payload["explainable_decision"] = evaluate(
                payload, analysis_source
            )
        except Exception as error:
            payload["explainable_decision"] = {
                "engine": "AEGIS Explainable Decision Engine",
                "decision": "UNKNOWN",
                "severity": "UNASSESSED",
                "recommendation": "MANUAL_REVIEW",
                "source": source,
                "evidence": [],
                "explanation": (
                    "Explainable decision integration failed: "
                    + type(error).__name__
                ),
                "executed": False,
            }

        return result

    def _apply_aegis_threat_engine(self, result, feature_mask, source):
        if not isinstance(result, dict):
            return self._attach_aegis_explainable_decision(result, source)

        engine = self._aegis_threat_engine
        if engine is None:
            result["nasm_threat_engine"] = {
                "available": False,
                "executed": False,
                "status": "UNAVAILABLE",
                "error": self._aegis_threat_engine_error,
                "feature_mask": int(feature_mask),
                "source": source,
            }
            return self._attach_aegis_explainable_decision(result, source)

        try:
            mux_route = engine.select_analysis_path(source)
            analysis = engine.analyze(int(feature_mask))

            def read_value(obj, key, default=None):
                if isinstance(obj, dict):
                    return obj.get(key, default)
                return getattr(obj, key, default)

            decision = int(read_value(analysis, "decision_code",
                                      read_value(analysis, "decision", 2)))
            probability = int(read_value(analysis, "malicious_probability", 0))

            decision_names = {0: "BENIGN", 1: "MALICIOUS", 2: "UNKNOWN"}

            payload = {
                "available": True,
                "executed": True,
                "status": decision_names.get(decision, "UNKNOWN"),
                "decision": decision,
                "feature_mask": int(feature_mask),
                "malicious_probability_basis_points": probability,
                "malicious_probability_percent": round(probability / 100, 2),
                "benign_log_score": int(read_value(analysis, "benign_log_score", 0)),
                "malicious_log_score": int(read_value(analysis, "malicious_log_score", 0)),
                "source": source,
                "mux_route": mux_route,
            }

            if decision != 2:
                policy = engine.probability_policy(probability)
                severity = int(read_value(policy, "severity", 0))
                recommendation = int(read_value(policy, "recommendation", 0))
                payload["policy"] = {
                    "severity": {
                        0: "LOW", 1: "GUARDED", 2: "HIGH", 3: "CRITICAL"
                    }.get(severity, "UNKNOWN"),
                    "recommendation": {
                        0: "NORMAL_MONITORING",
                        1: "ENHANCED_MONITORING",
                        2: "SECURITY_REVIEW",
                        3: "ISOLATION_RECOMMENDED",
                    }.get(recommendation, "UNKNOWN"),
                }
            else:
                payload["policy"] = None

            status = getattr(engine, "training_status", None)
            if status is not None:
                payload["training_status"] = status

            result["nasm_threat_engine"] = payload

        except Exception as error:
            result["nasm_threat_engine"] = {
                "available": True,
                "executed": False,
                "status": "ERROR",
                "error": f"{type(error).__name__}: {error}",
                "feature_mask": int(feature_mask),
                "source": source,
            }

        return self._attach_aegis_explainable_decision(result, source)


    # _aegis_threat_engine_integration_v1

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

        nasm_feature_mask = self._aegis_packet_feature_mask(
            normalized, feature_values
        )
        self._apply_aegis_threat_engine(
            result, nasm_feature_mask, "NETWORK_PACKET"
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

        nasm_feature_mask = self._aegis_ocr_feature_mask(result)

        # Threat engine unavailable olsa bile OCR/text analizi tamamlanabilsin.
        self._apply_aegis_threat_engine(
            result, nasm_feature_mask, "OCR_TEXT_OR_IMAGE"
        )

        threat_result = result.get("nasm_threat_engine", {})
        if isinstance(threat_result, dict):
            mux_route = threat_result.get("mux_route")
            if mux_route:
                result["mux_route"] = mux_route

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



