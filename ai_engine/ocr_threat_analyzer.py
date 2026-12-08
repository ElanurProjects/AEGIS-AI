
import re
from urllib.parse import urlparse


class OCRThreatAnalyzer:

    def __init__(self):

        self.rules = {
            "credential_theft": [
                "enter your password",
                "verify your password",
                "confirm your password",
                "enter your credentials",
                "password required",
                "sifrenizi girin",
                "parolanizi dogrulayin",
                "hesabinizi dogrulayin"
            ],

            "phishing": [
                "account suspended",
                "account locked",
                "unusual activity",
                "verify your account",
                "confirm your account",
                "account verification",
                "security verification",
                "hesabiniz askıya alindi",
                "hesabiniz kilitlendi",
                "supheli etkinlik"
            ],

            "urgency": [
                "act immediately",
                "urgent action",
                "within 24 hours",
                "immediately",
                "right now",
                "limited time",
                "hemen islem yapin",
                "acil islem",
                "24 saat icinde"
            ],

            "financial_fraud": [
                "send payment",
                "transfer money",
                "bank details",
                "credit card",
                "payment required",
                "para transferi",
                "banka bilgileri",
                "kredi karti"
            ],

            "malicious_command": [
                "run as administrator",
                "disable antivirus",
                "turn off defender",
                "disable security",
                "antivirusu kapatin",
                "guvenlik duvarini kapatin"
            ],

            "suspicious_login": [
                "suspicious login",
                "unknown login",
                "unauthorized login",
                "unrecognized device",
                "unknown ip",
                "login detected",
                "new login detected",
                "supheli giris",
                "bilinmeyen giris"
            ]
        }

        self.category_weights = {
            "credential_theft": 35,
            "phishing": 25,
            "urgency": 15,
            "financial_fraud": 30,
            "malicious_command": 35,
            "suspicious_login": 20,
            "suspicious_url": 30
        }

    # ==================================================
    # TEXT NORMALIZATION
    # ==================================================

    def _normalize_text(self, text):

        text = text.casefold()

        replacements = {
            "ı": "i",
            "ğ": "g",
            "ü": "u",
            "ş": "s",
            "ö": "o",
            "ç": "c"
        }

        for old, new in replacements.items():
            text = text.replace(old, new)

        text = re.sub(r"\s+", " ", text)

        return text.strip()

    def _compact_text(self, text):

        return re.sub(
            r"[^a-z0-9]",
            "",
            self._normalize_text(text)
        )

    # ==================================================
    # OCR-AWARE INDICATOR MATCHING
    # ==================================================

    def _match_indicators(self, text, indicators):

        normalized = self._normalize_text(text)
        compact = self._compact_text(text)

        matched = []

        for indicator in indicators:

            normalized_indicator = self._normalize_text(
                indicator
            )

            compact_indicator = self._compact_text(
                indicator
            )

            if (
                normalized_indicator in normalized
                or compact_indicator in compact
            ):
                matched.append(indicator)

        return matched

    # ==================================================
    # URL EXTRACTION
    # ==================================================

    def _extract_urls(self, text):

        pattern = (
            r"(?:https?://|https?[:/\\]{0,3}|"
            r"http[i1l][:/\\]{0,3}|"
            r"hxxps?[:/\\]{0,3}|www\.)"
            r"[^\s<>\"']+"
        )

        matches = re.findall(
            pattern,
            text,
            flags=re.IGNORECASE
        )

        cleaned = []

        for item in matches:

            item = item.strip().rstrip(
                ".,;:!?)]}\"'"
            )

            if item and item not in cleaned:
                cleaned.append(item)

        return cleaned

    # ==================================================
    # URL ANALYSIS
    # ==================================================

    def _analyze_urls(self, urls):

        findings = []

        for original_url in urls:

            normalized = original_url.strip()

            corrected = normalized

            # Common OCR mistakes in URL schemes.
            corrected = re.sub(
                r"^http[i1l](?=[:/\\])",
                "http",
                corrected,
                flags=re.IGNORECASE
            )

            corrected = re.sub(
                r"^hxxps?",
                "https",
                corrected,
                flags=re.IGNORECASE
            )

            corrected = corrected.replace("\\", "/")

            if corrected.lower().startswith("www."):
                candidate = "http://" + corrected

            elif re.match(
                r"^https?://",
                corrected,
                flags=re.IGNORECASE
            ):
                candidate = corrected

            else:
                candidate = re.sub(
                    r"^https?",
                    "http",
                    corrected,
                    flags=re.IGNORECASE
                )

                candidate = "http://" + re.sub(
                    r"^http[:/]*",
                    "",
                    candidate,
                    flags=re.IGNORECASE
                )

            reasons = []

            try:

                parsed = urlparse(candidate)
                host = parsed.hostname or ""

                if parsed.scheme.lower() == "http":
                    reasons.append(
                        "HTTPS kullanilmiyor"
                    )

                if host.startswith("xn--") or ".xn--" in host:
                    reasons.append(
                        "Punycode alan adi"
                    )

                if "@" in normalized:
                    reasons.append(
                        "URL icerisinde @ karakteri"
                    )

                # IPv4 address detection.
                if re.fullmatch(
                    r"\d{1,3}(?:\.\d{1,3}){3}",
                    host
                ):

                    octets = host.split(".")

                    if all(
                        0 <= int(part) <= 255
                        for part in octets
                    ):
                        reasons.append(
                            "IP adresi tabanli baglanti"
                        )
                    else:
                        reasons.append(
                            "Gecersiz veya OCR hatali IP adresi"
                        )

                # Detect malformed numeric IP-like strings.
                elif re.search(
                    r"\d+\.\d+\.\d+\.\d+",
                    normalized
                ):
                    reasons.append(
                        "Supheli veya hatali IP benzeri adres"
                    )

                if not host:
                    reasons.append(
                        "URL alan adi okunamadi"
                    )

                if not reasons:
                    reasons.append(
                        "URL bulundu, ek supheli gosterge yok"
                    )

            except (ValueError, TypeError):

                reasons.append(
                    "URL ayrıştırma hatasi"
                )

            findings.append({
                "url": original_url,
                "normalized_url": candidate,
                "reasons": reasons
            })

        return findings

    # ==================================================
    # RISK SCORING
    # ==================================================

    def _calculate_risk(self, categories):

        score = sum(
            self.category_weights.get(category, 0)
            for category in categories
        )

        return min(100, score)

    def _get_risk_level(self, score):

        if score >= 60:
            return "HIGH"

        if score >= 30:
            return "MEDIUM"

        return "LOW"

    # ==================================================
    # MAIN ANALYSIS
    # ==================================================

    def analyze(self, text):

        if not isinstance(text, str):
            raise TypeError(
                "OCR metni string olmalidir."
            )

        findings = []

        normalized = self._normalize_text(text)

        # Text-based security rules.
        for category, indicators in self.rules.items():

            matched = self._match_indicators(
                normalized,
                indicators
            )

            if matched:

                findings.append({
                    "category": category,
                    "indicators": matched
                })

        # URL-based security rules.
        urls = self._extract_urls(text)

        suspicious_urls = self._analyze_urls(urls)

        if suspicious_urls:

            findings.append({
                "category": "suspicious_url",
                "indicators": suspicious_urls
            })

        categories = {
            item["category"]
            for item in findings
        }

        score = self._calculate_risk(categories)

        level = self._get_risk_level(score)

        return {
            "risk_score": score,
            "risk_level": level,
            "findings": findings,
            "detected_urls": urls,
            "analysis_type": "OCR_RULE_BASED_SECURITY",
            "matched_categories": sorted(categories),
            "explanation": (
                "Multiple security indicators detected."
                if findings
                else "No configured threat indicators detected."
            )
        }
