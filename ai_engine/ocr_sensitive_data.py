
import re


class OCRSensitiveDataDetector:

    PATTERNS = {
        "email": r"\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b",
        "ipv4": r"\b(?:\d{1,3}\.){3}\d{1,3}\b",
        "url": r"https?://[^\s<>\"']+",
        "phone": r"(?<!\w)(?:\+?\d{1,3}[\s.-]?)?(?:\(?\d{3,4}\)?[\s.-]?)\d{3}[\s.-]?\d{2,4}(?!\w)",
        "api_key_hint": r"(?i)\b(?:api[_-]?key|access[_-]?token|secret[_-]?key)\s*[:=]\s*[A-Za-z0-9_\-]{8,}",
        "private_key": r"-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----",
        "password_assignment": r"(?i)\b(?:password|passwd|parola|şifre)\s*[:=]\s*\S+"
    }

    def detect(self, text):
        if not isinstance(text, str):
            raise TypeError("Metin string olmalıdır.")

        findings = []

        for category, pattern in self.PATTERNS.items():
            matches = re.findall(pattern, text)

            if category == "ipv4":
                matches = [
                    item for item in matches
                    if all(0 <= int(part) <= 255 for part in item.split("."))
                ]

            if matches:
                findings.append({
                    "category": category,
                    "count": len(matches),
                    "matches": matches
                })

        return {
            "detected": bool(findings),
            "finding_count": sum(item["count"] for item in findings),
            "findings": findings
        }

    def redact(self, text):
        if not isinstance(text, str):
            raise TypeError("Metin string olmalıdır.")

        result = text

        for category, pattern in self.PATTERNS.items():
            replacement = f"[REDACTED:{category.upper()}]"
            result = re.sub(pattern, replacement, result)

        return result
