
from ai_engine.ocr_intelligence import AegisOCRIntelligence


class OCRSecurityService:

    def __init__(self, event_callback=None):
        self.intelligence = AegisOCRIntelligence()
        self.event_callback = event_callback
        self.analysis_count = 0

    def analyze_image(self, image_path, language="eng+tur"):
        result = self.intelligence.analyze_image(
            image_path,
            language=language
        )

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
