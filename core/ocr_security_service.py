
from ai_engine.ocr_intelligence import AegisOCRIntelligence


class OCRSecurityService:

    def __init__(self, event_callback=None):
        self.intelligence = AegisOCRIntelligence()
        self.event_callback = event_callback
        self.analysis_count = 0
        self.threat_engine = None
        self.threat_engine_error = None
        try:
            from ai_engine.threat_engine_bridge import ThreatEngineBridge
            self.threat_engine = ThreatEngineBridge()
        except Exception as error:
            self.threat_engine_error = f"{type(error).__name__}: {error}"



    def _apply_native_engine(self, result):
        if not isinstance(result, dict):
            return result
        try:
            from core.security_lab import SecurityLab
            if self.threat_engine is None:
                raise RuntimeError(self.threat_engine_error or "NASM engine unavailable")

            mask = SecurityLab._aegis_ocr_feature_mask(result)
            route = self.threat_engine.select_analysis_path("OCR_TEXT_OR_IMAGE")
            analysis = self.threat_engine.analyze(mask)
            decision = analysis["decision"]
            probability = analysis["malicious_probability"]

            result["nasm_threat_engine"] = {
                "available": True,
                "executed": True,
                "status": decision,
                "feature_mask": mask,
                "malicious_probability_basis_points": probability,
                "benign_log_score": analysis["benign_log_score"],
                "malicious_log_score": analysis["malicious_log_score"],
                "policy": (
                    self.threat_engine.probability_policy(probability)
                    if decision != "UNKNOWN" else None
                ),
                "training_status": self.threat_engine.training_status,
                "classification_ready": self.threat_engine.classification_ready,
                "source": "OCR_TEXT_OR_IMAGE",
                "mux_route": route,
            }
        except Exception as error:
            result["nasm_threat_engine"] = {
                "available": self.threat_engine is not None,
                "executed": False,
                "status": "ERROR",
                "error": f"{type(error).__name__}: {error}",
                "source": "OCR_TEXT_OR_IMAGE",
            }
        return result

    def analyze_image(self, image_path, language="eng+tur"):
        result = self.intelligence.analyze_image(
            image_path,
            language=language
        )
        result = self._apply_native_engine(result)

        self.analysis_count += 1

        threat = result["threat_analysis"]

        event = {
            "source": "OCR_INTELLIGENCE",
            "event_type": "IMAGE_TEXT_ANALYSIS",
            "image": result["image"],
            "risk_score": threat["risk_score"],
            "risk_level": threat["risk_level"],
            "findings": threat["findings"],
            "extracted_text": result["extracted_text"]
        }

        if self.event_callback and threat["risk_level"] != "LOW":
            try:
                self.event_callback(event)
            except Exception as error:
                event["callback_error"] = str(error)

        return {
            **result,
            "security_event": event
        }

    def analyze_text(self, text):
        result = self.intelligence.analyze_text(text)
        result = self._apply_native_engine(result)

        self.analysis_count += 1

        event = {
            "source": "OCR_INTELLIGENCE",
            "event_type": "TEXT_ANALYSIS",
            **result
        }

        if self.event_callback and result["risk_level"] != "LOW":
            try:
                self.event_callback(event)
            except Exception as error:
                event["callback_error"] = str(error)

        return event

    def status(self):
        return {
            "service": "OCR SECURITY SERVICE",
            "available": True,
            "analysis_count": self.analysis_count,
            "engine": self.intelligence.get_status()
        }
