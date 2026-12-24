from datetime import datetime, timezone

class AegisReasoningEngine:
    """Evidence-based reasoning layer. Does not make final security decisions."""

    def analyze(self, feature_result):
        if not isinstance(feature_result, dict):
            raise TypeError("feature_result must be a dictionary")

        groups = feature_result.get("feature_groups", {})
        evidence = []
        concerns = []
        uncertainties = []
        explanations = []

        if not isinstance(groups, dict):
            groups = {}

        kind = str(feature_result.get("input_type", "unknown")).lower()

        if "url" in groups:
            f = groups["url"]
            if f.get("uses_https"):
                evidence.append("URL uses HTTPS.")
            else:
                concerns.append("URL does not use HTTPS.")

            if f.get("hostname_is_ip"):
                concerns.append("URL hostname is an IP address.")
            if f.get("punycode_domain"):
                concerns.append("URL contains a punycode domain.")
            if f.get("contains_at_symbol"):
                concerns.append("URL contains an @ symbol.")
            if f.get("hyphen_count", 0) >= 2:
                concerns.append("Hostname contains multiple hyphens.")
            if f.get("heuristic_findings"):
                concerns.extend(
                    "URL heuristic: " + str(x)
                    for x in f["heuristic_findings"]
                )
            if not concerns:
                evidence.append("No listed URL indicators were found.")
            uncertainties.append(
                "URL heuristics cannot establish whether a website is malicious."
            )

        if "text" in groups:
            f = groups["text"]
            for value in f.get("credential_language_matches", []):
                concerns.append("Credential-related language: " + str(value))
            for value in f.get("urgency_language_matches", []):
                concerns.append("Urgency language: " + str(value))
            for value in f.get("malware_language_matches", []):
                concerns.append("Malware-related language: " + str(value))
            for item in f.get("engine_findings", []):
                evidence.append("Text engine finding: " + str(item))
            if f.get("engine_risk_level") is not None:
                evidence.append(
                    "Source engine risk level: " + str(f["engine_risk_level"])
                )
            if f.get("engine_risk_score") is not None:
                evidence.append(
                    "Source engine risk score: " + str(f["engine_risk_score"])
                )
            uncertainties.append(
                "Keyword matches are indicators, not proof of phishing or malware."
            )

        if "network_packet" in groups:
            f = groups["network_packet"]
            raw = f.get("assembly_input_features", {})
            if isinstance(raw, dict):
                for key in ("packet_rate", "failed_connections", "unusual_port"):
                    if raw.get(key):
                        concerns.append(
                            "Assembly input indicator " + key + ": " + str(raw[key])
                        )

            if f.get("effective_assembly_decision"):
                evidence.append(
                    "NASM Assembly result: " +
                    str(f["effective_assembly_decision"])
                )
            if f.get("effective_assembly_risk_score") is not None:
                evidence.append(
                    "NASM Assembly risk score: " +
                    str(f["effective_assembly_risk_score"])
                )

            if (
                f.get("engine_severity") == "LOW"
                and f.get("effective_assembly_decision") in ("WARNING", "CRITICAL")
            ):
                concerns.append(
                    "Analysis sources disagree: engine severity is LOW, "
                    "while Assembly reports " +
                    str(f["effective_assembly_decision"]) + "."
                )

            uncertainties.append(
                "Network threat model training status must be checked; "
                "UNKNOWN is not a benign classification."
            )

        if "image" in groups:
            f = groups["image"]
            if f.get("ocr_text_available"):
                evidence.append(
                    "OCR extracted " +
                    str(f.get("ocr_character_count", 0)) + " characters."
                )
            else:
                uncertainties.append("No readable OCR text was extracted.")
            if f.get("detected_urls"):
                evidence.append(
                    "URLs extracted from image: " + str(f["detected_urls"])
                )
            if f.get("suspicious_urls"):
                concerns.append(
                    "Image analysis reported suspicious URLs: " +
                    str(f["suspicious_urls"])
                )
            uncertainties.append(
                "OCR errors may affect text and URL interpretation."
            )

        if not evidence and not concerns:
            uncertainties.append("No sufficient indicators were available.")

        if concerns:
            summary = (
                "Potential risk indicators require downstream evaluation."
            )
        elif evidence:
            summary = (
                "Evidence was extracted; no strong concern was established "
                "by this reasoning pass."
            )
        else:
            summary = "Insufficient evidence for a meaningful assessment."

        return {
            "input_type": kind,
            "reasoning_engine": "AEGIS EVIDENCE REASONING ENGINE",
            "reasoning_status": "REASONING_COMPLETED",
            "summary": summary,
            "evidence": evidence,
            "concerns": concerns,
            "uncertainties": uncertainties,
            "explanation_count": len(evidence) + len(concerns) + len(uncertainties),
            "source_feature_count": feature_result.get("feature_count", 0),
            "decision_made": False,
            "risk_decision_made": False,
            "requires_downstream_decision": True,
            "created_at": datetime.now(timezone.utc).isoformat()
        }
