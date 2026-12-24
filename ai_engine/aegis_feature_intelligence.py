import re
from urllib.parse import urlparse


class AegisFeatureIntelligence:

    def analyze(self, perception):
        if not isinstance(perception, dict):
            raise TypeError("perception must be a dictionary")

        outer_kind = str(perception.get("input_type", "unknown")).lower()
        nested = perception.get("data")

        if isinstance(nested, dict) and (
            "extracted" in nested or "engine_result" in nested
        ):
            perception = nested

        kind = str(perception.get("input_type", outer_kind)).lower()
        extracted = perception.get("extracted", {})
        engine = perception.get("engine_result", {})

        if not isinstance(extracted, dict):
            extracted = {}
        if not isinstance(engine, dict):
            engine = {}

        groups = {}

        if kind == "url":
            url = str(extracted.get("url", "") or "")
            parsed = urlparse(url if "://" in url else "http://" + url)
            host = parsed.hostname or ""
            findings = extracted.get("findings", [])
            groups["url"] = {
                "url_length": len(url),
                "uses_https": parsed.scheme.lower() == "https",
                "hostname": host,
                "hostname_is_ip": bool(re.fullmatch(r"[0-9.]+", host)),
                "punycode_domain": "xn--" in host.lower(),
                "hyphen_count": host.count("-"),
                "subdomain_count": max(0, len(host.split(".")) - 2),
                "contains_at_symbol": "@" in url,
                "has_query": bool(parsed.query),
                "path_depth": len([x for x in parsed.path.split("/") if x]),
                "heuristic_findings": findings,
                "perception_suspicious": bool(extracted.get("suspicious", False))
            }

        elif kind == "text":
            text = str(
                extracted.get("text")
                or engine.get("extracted_text")
                or ""
            )
            lower = text.lower()
            urls = re.findall(r"https?://\S+", text, flags=re.IGNORECASE)
            findings = engine.get("findings", [])
            groups["text"] = {
                "character_count": len(text),
                "word_count": len(text.split()),
                "url_count": len(urls),
                "detected_urls": urls,
                "credential_language_matches": [
                    x for x in ("password", "login", "credential", "?ifre", "parola")
                    if x in lower
                ],
                "urgency_language_matches": [
                    x for x in ("urgent", "immediately", "act now", "acil", "hemen")
                    if x in lower
                ],
                "malware_language_matches": [
                    x for x in ("ransomware", "malware", "trojan", "zararl? yaz?l?m")
                    if x in lower
                ],
                "engine_findings": findings,
                "engine_risk_level": engine.get("risk_level"),
                "engine_risk_score": engine.get("risk_score")
            }

        elif kind == "network_packet":
            raw = extracted.get("features", {})
            engine_features = engine.get("features", {})
            if not isinstance(raw, dict):
                raw = {}
            if not isinstance(engine_features, dict):
                engine_features = {}

            merged = {**raw, **engine_features}

            assembly = engine.get("assembly", {})
            if isinstance(assembly, dict):
                input_features = assembly.get("input_features", {})
                if isinstance(input_features, dict):
                    merged["assembly_input_features"] = input_features
                merged["assembly_risk_score"] = assembly.get("risk_score")
                merged["assembly_decision"] = assembly.get("decision_name")
                merged["assembly_feature_mask"] = assembly.get(
                    "feature_mask",
                    merged.get("assembly_feature_mask")
                )

            keys = (
                "packet_size", "packet_rate", "failed_connections",
                "unusual_port", "assembly_feature_mask", "large_packet",
                "high_packet_rate", "connection_resets",
                "uncommon_destination_port",
                "assembly_input_features",
                "assembly_risk_score",
                "assembly_decision"
            )
            groups["network_packet"] = {
                key: merged[key] for key in keys if key in merged
            }
            groups["network_packet"].update({
                "protocol": engine.get("protocol"),
                "destination_port": engine.get("destination_port"),
                "risk_score": engine.get("risk_score"),
                "severity": engine.get("severity"),
                "engine_risk_score": engine.get("risk_score"),
                "engine_severity": engine.get("severity"),
                "effective_assembly_risk_score": (
                    assembly.get("risk_score")
                    if isinstance(assembly, dict) else None
                ),
                "effective_assembly_decision": (
                    assembly.get("decision_name")
                    if isinstance(assembly, dict) else None
                ),
                "nasm_feature_mask": (
                    engine.get("nasm_threat_engine", {}).get("feature_mask")
                    if isinstance(engine.get("nasm_threat_engine"), dict) else None
                )
            })

        elif kind == "image":
            text = str(engine.get("extracted_text", "") or "")
            urls = engine.get("urls", [])
            qr = engine.get("qr_codes", [])
            groups["image"] = {
                "ocr_text_available": bool(text),
                "ocr_character_count": len(text),
                "detected_urls": urls if isinstance(urls, list) else [],
                "detected_url_count": len(urls) if isinstance(urls, list) else 0,
                "qr_code_count": len(qr) if isinstance(qr, list) else 0,
                "suspicious_urls": engine.get("suspicious_urls", []),
                "risk_score": engine.get("risk_score"),
                "decision": engine.get("decision")
            }

        else:
            groups["general"] = {
                "input_type": kind,
                "data_available": bool(extracted or engine)
            }

        flat = {
            group + "." + key: value
            for group, values in groups.items()
            for key, value in values.items()
            if value is not None
        }

        return {
            "input_type": kind,
            "feature_groups": groups,
            "features": flat,
            "feature_count": len(flat),
            "status": "FEATURE_EXTRACTION_COMPLETED",
            "decision_made": False,
            "risk_decision_made": False
        }
