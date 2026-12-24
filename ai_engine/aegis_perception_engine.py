from datetime import datetime, timezone


class AegisPerceptionEngine:
    """Unified AEGIS input perception layer."""

    def __init__(self, security_lab):
        self.name = "AEGIS PERCEPTION ENGINE"
        self.version = "1.0"
        self.security = security_lab
        self.vision = None
        self.last_result = None

    def _get_vision(self):
        if self.vision is None:
            from ai_engine.vision_engine import AegisVisionEngine
            self.vision = AegisVisionEngine()
        return self.vision

    def perceive(self, input_type, data, language="eng+tur"):
        kind = str(input_type).strip().lower()
        aliases = {
            "website": "url", "web": "url",
            "document": "image", "screenshot": "image",
            "traffic": "network_packet", "network": "network_packet",
            "packet": "network_packet",
        }
        kind = aliases.get(kind, kind)

        if kind not in {"url", "text", "image", "network_packet"}:
            raise ValueError(f"Unsupported perception input: {kind}")
        if data is None or data == "":
            raise ValueError("Perception input cannot be empty.")

        if kind == "url":
            value = str(data).strip()
            if not value:
                raise ValueError("URL cannot be empty.")
            engine_result = self._get_vision()._analyze_url(value)
            extracted = {
                "url": value,
                "findings": engine_result.get("findings", []),
                "suspicious": engine_result.get("suspicious", False),
            }
            engine = "AEGIS VISION URL HEURISTICS"

        elif kind == "text":
            value = str(data)
            engine_result = self.security.analyze_text(value)
            extracted = {"text": value, "character_count": len(value)}
            engine = "AEGIS SECURITY TEXT INTELLIGENCE"

        elif kind == "image":
            engine_result = self._get_vision().analyze_image(str(data))
            extracted = {
                "text": engine_result.get("extracted_text", ""),
                "urls": engine_result.get("urls", []),
                "qr_codes": engine_result.get("qr_codes", []),
                "evidence": engine_result.get("evidence", {}),
            }
            engine = "AEGIS VISION ENGINE"

        else:
            if not isinstance(data, dict):
                raise TypeError("Network packet input must be a dictionary.")
            engine_result = self.security.analyze_packet(dict(data))
            extracted = {
                "features": engine_result.get("features", {}),
                "feature_explanations": engine_result.get(
                    "feature_explanations", {}
                ),
                "assembly_feature_mask": engine_result.get(
                    "assembly_feature_mask"
                ),
            }
            engine = "AEGIS PACKET ANALYZER + NASM"

        result = {
            "timestamp": datetime.now(timezone.utc).isoformat(),
            "perception_engine": self.name,
            "version": self.version,
            "input_type": kind,
            "source_engine": engine,
            "extracted": extracted,
            "engine_result": engine_result,
            "status": "PERCEPTION_COMPLETED",
            "decision_made": False,
        }
        self.last_result = result
        return result
