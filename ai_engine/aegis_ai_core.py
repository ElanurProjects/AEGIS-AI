from dataclasses import dataclass, asdict
from datetime import datetime, timezone
from typing import Any


@dataclass
class AIAnalysisPlan:
    objective: str
    input_type: str
    selected_model: str
    processing_path: str
    reason: str
    confidence: float
    requires_review: bool


class AegisAICore:
    """
    Central AI orchestration layer.
    Model predictions inform the plan; security policies
    remain responsible for authorizing consequential actions.
    """

    def __init__(self):
        self.name = "AEGIS AI CORE"
        self.version = "1.0"
        self.last_decision = None

    def create_plan(
        self,
        input_type: str,
        objective: str,
        available_models: list[str] | None = None,
    ) -> dict[str, Any]:

        models = available_models or [
            "UCI_PHISHING",
            "OCR_INTELLIGENCE",
            "ANOMALY_DETECTION",
            "EXPLAINABLE_AI",
        ]

        normalized_type = input_type.strip().lower()
        normalized_objective = objective.strip()

        if not normalized_objective:
            raise ValueError("Analysis objective cannot be empty.")

        if normalized_type in {"url", "website", "web"}:
            selected_model = "UCI_PHISHING"
            path = "UCI_PHISHING_30_FEATURE"
            reason = "Website input requires phishing analysis."

        elif normalized_type in {"image", "document", "screenshot"}:
            selected_model = "OCR_INTELLIGENCE"
            path = "OCR_TEXT_EXTRACTION"
            reason = "Visual input requires text extraction first."

        elif normalized_type in {"network", "packet", "traffic"}:
            selected_model = "ANOMALY_DETECTION"
            path = "NETWORK_THREAT_ANALYSIS"
            reason = "Network input requires anomaly and threat analysis."

        else:
            selected_model = "EXPLAINABLE_AI"
            path = "GENERAL_ANALYSIS"
            reason = "General input requires an available analysis path."

        if selected_model not in models:
            raise RuntimeError(
                f"Required model is unavailable: {selected_model}"
            )

        plan = AIAnalysisPlan(
            objective=normalized_objective,
            input_type=normalized_type,
            selected_model=selected_model,
            processing_path=path,
            reason=reason,
            confidence=0.0,
            requires_review=True,
        )

        self.last_decision = {
            "timestamp": datetime.now(timezone.utc).isoformat(),
            "core": self.name,
            "version": self.version,
            "decision": asdict(plan),
            "status": "PLAN_CREATED_NOT_EXECUTED",
        }

        return self.last_decision


aegis_ai_core = AegisAICore()
