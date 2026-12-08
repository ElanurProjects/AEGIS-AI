
import os
import re
import hashlib
from datetime import datetime, timezone

import cv2
import numpy as np
import pytesseract

from PIL import Image, ImageChops, ImageEnhance, ImageStat

from ai_engine.assembly_bridge import run_visual_assembly


TESSERACT_PATH = r"C:\Program Files\Tesseract-OCR\tesseract.exe"

if os.path.isfile(TESSERACT_PATH):
    pytesseract.pytesseract.tesseract_cmd = TESSERACT_PATH


class AegisVisionEngine:

    PHISHING_WORDS = (
        "verify your account",
        "verify account",
        "account suspended",
        "account locked",
        "confirm your identity",
        "update your password",
        "unusual activity",
        "security alert",
        "login immediately",
        "click here",
        "hesabınızı doğrulayın",
        "hesabinizı doğrulayın",
        "hesabınız askıya alındı",
        "şifrenizi güncelleyin",
        "acil giriş",
        "hesabınız kilitlendi",
        "kimliğinizi doğrulayın",
    )

    URGENCY_WORDS = (
        "urgent",
        "immediately",
        "within 24 hours",
        "limited time",
        "act now",
        "acil",
        "hemen",
        "derhal",
        "son uyarı",
        "son ihtar",
    )

    MALWARE_WORDS = (
        "download and run",
        "disable antivirus",
        "disable defender",
        "install this file",
        "run this command",
        "antivirus kapat",
        "güvenlik duvarını kapat",
    )

    SHORTENERS = (
        "bit.ly",
        "tinyurl.com",
        "t.co",
        "is.gd",
        "cutt.ly",
        "rb.gy",
        "ow.ly",
    )

    BRANDS = (
        "paypal",
        "microsoft",
        "google",
        "apple",
        "amazon",
        "netflix",
        "facebook",
        "instagram",
    )

    URL_PATTERN = re.compile(
        r"(?:https?://|www\.)[^\s<>\"']+",
        re.IGNORECASE
    )

    def __init__(self):

        self.last_report = None

    # ========================================================
    # IMAGE VALIDATION
    # ========================================================

    @staticmethod
    def _validate_image(image_path):

        if not os.path.isfile(image_path):
            raise FileNotFoundError(image_path)

        try:
            with Image.open(image_path) as image:
                image.verify()

        except Exception as error:
            raise ValueError(
                f"Invalid image file: {error}"
            ) from error

    # ========================================================
    # OCR
    # ========================================================

    def _extract_text(self, image_path):

        image = Image.open(image_path).convert("RGB")

        image = ImageEnhance.Contrast(image).enhance(1.5)

        try:

            text = pytesseract.image_to_string(
                image,
                lang="tur+eng",
                config="--psm 6"
            )

            return text, "OCR_SUCCESS_TUR_ENG"

        except pytesseract.TesseractError:

            text = pytesseract.image_to_string(
                image,
                lang="eng",
                config="--psm 6"
            )

            return text, "OCR_SUCCESS_ENG_ONLY"

    # ========================================================
    # URL EXTRACTION
    # ========================================================

    def _extract_urls(self, text):

        urls = self.URL_PATTERN.findall(text or "")

        cleaned = []

        for url in urls:

            url = url.rstrip(".,;:!?)]}")

            if url and url not in cleaned:
                cleaned.append(url)

        return cleaned

    # ========================================================
    # URL SECURITY ANALYSIS
    # ========================================================

    def _analyze_url(self, url):

        lower = url.lower()

        findings = []

        if not lower.startswith("https://"):
            findings.append("NO_HTTPS")

        if "xn--" in lower:
            findings.append("PUNYCODE_DOMAIN")

        if "@" in url:
            findings.append("AT_SYMBOL")

        if any(shortener in lower for shortener in self.SHORTENERS):
            findings.append("URL_SHORTENER")

        if len(url) > 120:
            findings.append("LONG_URL")

        host_match = re.search(
            r"^(?:https?://)?([^/:?#]+)",
            lower
        )

        host = host_match.group(1) if host_match else ""

        if re.fullmatch(
            r"(?:\d{1,3}\.){3}\d{1,3}",
            host
        ):
            findings.append("IP_ADDRESS_HOST")

        if host.count("-") >= 3:
            findings.append("MANY_HYPHENS")

        return {
            "url": url,
            "suspicious": bool(findings),
            "is_suspicious": bool(findings),
            "findings": findings,
        }

    # ========================================================
    # QR CODE ANALYSIS
    # ========================================================

    def _decode_qr_codes(self, image_path):

        try:

            image_data = np.fromfile(
                image_path,
                dtype=np.uint8
            )

            image = cv2.imdecode(
                image_data,
                cv2.IMREAD_COLOR
            )

            if image is None:
                return []

            detector = cv2.QRCodeDetector()

            results = []

            try:

                success, decoded, points, _ = (
                    detector.detectAndDecodeMulti(image)
                )

                if success:

                    for value in decoded:

                        if value:
                            results.append(value)

            except cv2.error:
                pass

            if not results:

                value, points, _ = detector.detectAndDecode(image)

                if value:
                    results.append(value)

            return list(dict.fromkeys(results))

        except Exception:
            return []

    # ========================================================
    # TEXT ANALYSIS
    # ========================================================

    def _analyze_text(self, text):

        lower = (text or "").lower()

        phishing = [
            word for word in self.PHISHING_WORDS
            if word in lower
        ]

        urgency = [
            word for word in self.URGENCY_WORDS
            if word in lower
        ]

        malware = [
            word for word in self.MALWARE_WORDS
            if word in lower
        ]

        brands = [
            brand for brand in self.BRANDS
            if brand in lower
        ]

        return {
            "phishing_words": phishing,
            "urgency_words": urgency,
            "malware_words": malware,
            "brand_mentions": brands,
            "phishing_detected": bool(phishing),
        }

    # ========================================================
    # IMAGE METADATA
    # ========================================================

    def _extract_metadata(self, image_path):

        with Image.open(image_path) as image:

            metadata = {
                "format": image.format,
                "width": image.width,
                "height": image.height,
                "mode": image.mode,
                "file_size": os.path.getsize(image_path),
            }

            try:
                metadata["exif_fields"] = len(
                    image.getexif()
                )
            except Exception:
                metadata["exif_fields"] = 0

            return metadata

    # ========================================================
    # BASIC IMAGE INTEGRITY CHECK
    # ========================================================

    def _analyze_image_integrity(self, image_path):

        result = {
            "ela_available": False,
            "ela_mean": None,
            "integrity_note": "No manipulation conclusion.",
        }

        try:

            with Image.open(image_path) as original:

                if original.format != "JPEG":
                    return result

                original = original.convert("RGB")

                import tempfile

                with tempfile.NamedTemporaryFile(
                    suffix=".jpg",
                    delete=False
                ) as temporary:

                    temp_path = temporary.name

                try:

                    original.save(
                        temp_path,
                        "JPEG",
                        quality=90
                    )

                    with Image.open(temp_path) as recompressed:

                        difference = ImageChops.difference(
                            original,
                            recompressed.convert("RGB")
                        )

                        difference = ImageEnhance.Brightness(
                            difference
                        ).enhance(10)

                        statistics = ImageStat.Stat(
                            difference
                        )

                        ela_mean = sum(
                            statistics.mean
                        ) / len(statistics.mean)

                        result.update({
                            "ela_available": True,
                            "ela_mean": round(ela_mean, 3),
                            "integrity_note": (
                                "ELA is an indicator only; "
                                "it cannot prove image manipulation."
                            ),
                        })

                finally:

                    if os.path.exists(temp_path):
                        os.remove(temp_path)

        except Exception as error:

            result["integrity_error"] = str(error)

        return result

    # ========================================================
    # MAIN IMAGE ANALYSIS
    # ========================================================

    def analyze_image(self, image_path):

        image_path = os.path.abspath(
            os.path.expanduser(str(image_path))
        )

        self._validate_image(image_path)

        # 1. OCR
        extracted_text, ocr_status = self._extract_text(
            image_path
        )

        # 2. Text security indicators
        text_analysis = self._analyze_text(
            extracted_text
        )

        # 3. URLs
        urls = self._extract_urls(
            extracted_text
        )

        url_results = [
            self._analyze_url(url)
            for url in urls
        ]

        suspicious_urls = [
            item for item in url_results
            if item["suspicious"]
        ]

        # 4. QR codes
        qr_codes = self._decode_qr_codes(
            image_path
        )

        qr_results = []

        for value in qr_codes:

            if (
                value.lower().startswith("http://")
                or value.lower().startswith("https://")
                or value.lower().startswith("www.")
            ):

                qr_url = self._analyze_url(value)

                qr_results.append({
                    "content": value,
                    "type": "URL",
                    "suspicious": qr_url["suspicious"],
                    "findings": qr_url["findings"],
                })

            else:

                qr_results.append({
                    "content": value,
                    "type": "TEXT",
                    "suspicious": False,
                    "findings": [],
                })

        suspicious_qr = [
            item for item in qr_results
            if item["suspicious"]
        ]

        # 5. Metadata
        metadata = self._extract_metadata(
            image_path
        )

        # 6. Image integrity indicators
        integrity = self._analyze_image_integrity(
            image_path
        )

        # 7. Security indicators
        phishing_detected = (
            text_analysis["phishing_detected"]
            or bool(text_analysis["urgency_words"])
            and bool(text_analysis["brand_mentions"])
        )

        suspicious_url_detected = bool(
            suspicious_urls or suspicious_qr
        )

        qr_risk = bool(suspicious_qr)

        metadata_risk = False

        # Metadata is descriptive; unusual metadata alone
        # is not treated as proof of malicious content.
        # No automatic metadata threat is inferred.

        # 8. Python-side evidence score.
        risk_score = 0

        if phishing_detected:
            risk_score += 35

        if suspicious_url_detected:
            risk_score += 35

        if qr_risk:
            risk_score += 15

        if text_analysis["malware_words"]:
            risk_score += 20

        risk_score = min(100, risk_score)

        if risk_score >= 85:
            decision = "CRITICAL"

        elif risk_score >= 60:
            decision = "HIGH"

        elif risk_score >= 30:
            decision = "MEDIUM"

        else:
            decision = "LOW"

        # 9. Assembly visual analysis.
        assembly = run_visual_assembly(
            int(bool(phishing_detected)),
            int(bool(suspicious_url_detected)),
            int(bool(qr_risk)),
            int(bool(metadata_risk)),
        )

        # Assembly availability is reported separately.
        assembly_available = (
            isinstance(assembly, dict)
            and assembly.get("available") is True
        )

        # 10. Evidence.
        evidence = {
            "phishing_detected": bool(phishing_detected),
            "suspicious_url_detected": bool(
                suspicious_url_detected
            ),
            "qr_risk": bool(qr_risk),
            "metadata_risk": bool(metadata_risk),
            "malware_language_detected": bool(
                text_analysis["malware_words"]
            ),
        }

        report = {
            "timestamp": datetime.now(
                timezone.utc
            ).astimezone().isoformat(),

            "source": "VISION",
            "analysis_source": "VISION",

            "image_path": image_path,

            "status": ocr_status,
            "ocr_status": ocr_status,

            "extracted_text": extracted_text,

            "text_analysis": text_analysis,

            "urls": urls,
            "url_analysis": url_results,
            "suspicious_urls": suspicious_urls,

            "qr_codes": qr_codes,
            "qr_results": qr_results,
            "suspicious_qr": suspicious_qr,

            "metadata": metadata,
            "metadata_risk": metadata_risk,

            "image_integrity": integrity,

            "phishing_detected": bool(phishing_detected),
            "phishing_indicator": int(bool(phishing_detected)),

            "suspicious_url_detected": bool(
                suspicious_url_detected
            ),

            "suspicious_url_indicator": int(
                bool(suspicious_url_detected)
            ),

            "qr_risk": int(bool(qr_risk)),
            "metadata_risk_indicator": int(
                bool(metadata_risk)
            ),

            "risk_score": risk_score,
            "combined_risk": risk_score,

            "decision": decision,
            "risk_level": decision,
            "severity": decision,

            "is_threat": decision in (
                "HIGH",
                "CRITICAL"
            ),

            "assembly": assembly,
            "assembly_available": assembly_available,

            "evidence": evidence,

            "limitations": [
                "OCR may misread text in low-quality images.",
                "URL indicators are heuristic and do not establish maliciousness.",
                "QR presence alone is not considered malicious.",
                "ELA cannot prove image manipulation.",
                "The risk score is a heuristic, not a validated probability.",
            ],
        }

        self.last_report = report

        return report

    # ========================================================
    # COMPATIBILITY METHODS
    # ========================================================

    def analyze(self, image_path):
        return self.analyze_image(image_path)

    def process_image(self, image_path):
        return self.analyze_image(image_path)

    def scan_image(self, image_path):
        return self.analyze_image(image_path)

    def get_last_report(self):

        if self.last_report is None:
            return None

        return dict(self.last_report)
