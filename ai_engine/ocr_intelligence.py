
from ai_engine.ocr_engine import AegisOCREngine
from ai_engine.ocr_threat_analyzer import OCRThreatAnalyzer


class AegisOCRIntelligence:

    def __init__(self):
        self.ocr = AegisOCREngine()
        self.threat_analyzer = OCRThreatAnalyzer()
        self.history = []

    def analyze_image(self, image_path, language="eng+tur"):
        ocr_result = self.ocr.extract_text(
            image_path,
            language=language
        )

        threat_result = self.threat_analyzer.analyze(
            ocr_result["text"]
        )

        result = {
            "success": ocr_result["success"],
            "image": ocr_result["image"],
            "extracted_text": ocr_result["text"],
            "word_count": ocr_result["word_count"],
            "ocr_confidence": ocr_result["average_confidence"],
            "threat_analysis": threat_result,
            "engine": "AEGIS OCR INTELLIGENCE"
        }

        self.history.append(result)
        return result

    def analyze_text(self, text):
        return self.threat_analyzer.analyze(text)

    def get_history(self):
        return list(self.history)

    def get_status(self):
        return {
            "ocr": self.ocr.get_status(),
            "threat_analyzer": True,
            "history_count": len(self.history)
        }

    def clear_history(self):
        self.history.clear()
