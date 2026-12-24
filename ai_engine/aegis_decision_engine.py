class AegisDecisionEngine:
    """Selects the next analysis strategy from reasoning evidence."""

    def decide(self, reasoning):
        if not isinstance(reasoning, dict):
            raise TypeError("reasoning must be a dictionary")

        kind = str(reasoning.get("input_type", "unknown")).lower()
        concerns = reasoning.get("concerns", [])
        evidence = reasoning.get("evidence", [])
        uncertainties = reasoning.get("uncertainties", [])

        if not isinstance(concerns, list):
            concerns = []
        if not isinstance(evidence, list):
            evidence = []
        if not isinstance(uncertainties, list):
            uncertainties = []

        concern_text = " ".join(str(x).lower() for x in concerns)
        evidence_text = " ".join(str(x).lower() for x in evidence)

        score = min(100, len(concerns) * 15 + len(evidence) * 5)
        if "disagree" in concern_text:
            score = min(100, score + 20)
        if "unknown" in " ".join(str(x).lower() for x in uncertainties):
            score = min(100, score + 10)

        if kind == "url":
            strategy = "DEEP_URL_ANALYSIS"
            next_action = "RUN_URL_REPUTATION_AND_FEATURE_VALIDATION"
            path = "URL_SECURITY_ANALYSIS"
        elif kind == "text":
            strategy = "PHISHING_AND_CONTENT_VERIFICATION"
            next_action = "VERIFY_TEXT_INDICATORS_AND_LINKS"
            path = "TEXT_THREAT_ANALYSIS"
        elif kind == "network_packet":
            strategy = "NETWORK_ANOMALY_VALIDATION"
            next_action = "CROSS_CHECK_NASM_AND_NETWORK_ENGINE"
            path = "NETWORK_THREAT_ANALYSIS"
        elif kind == "image":
            strategy = "OCR_AND_EXTRACTED_CONTENT_VALIDATION"
            next_action = "VERIFY_OCR_TEXT_AND_EXTRACTED_URLS"
            path = "IMAGE_CONTENT_ANALYSIS"
        else:
            strategy = "GENERAL_EVIDENCE_REVIEW"
            next_action = "REQUEST_ADDITIONAL_ANALYSIS"
            path = "GENERAL_ANALYSIS"

        if not concerns and not evidence:
            priority = "INSUFFICIENT_DATA"
            next_action = "COLLECT_MORE_FEATURES"
        elif score >= 60:
            priority = "HIGH"
        elif score >= 25:
            priority = "MEDIUM"
        else:
            priority = "LOW"

        if "disagree" in concern_text:
            next_action = "RECONCILE_CONFLICTING_ANALYSIS_SOURCES"

        return {
            "decision_engine": "AEGIS AI DECISION ENGINE",
            "status": "STRATEGY_SELECTED",
            "input_type": kind,
            "selected_strategy": strategy,
            "selected_analysis_path": path,
            "next_action": next_action,
            "priority": priority,
            "reasoning_score": score,
            "selection_explanation": (
                "Strategy selected using the available evidence, concerns "
                "and uncertainty indicators."
            ),
            "evidence_count": len(evidence),
            "concern_count": len(concerns),
            "uncertainty_count": len(uncertainties),
            "security_verdict": "NOT_DECIDED",
            "execution_started": False
        }
