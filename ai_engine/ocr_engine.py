
import os
import shutil
from pathlib import Path

import pytesseract
from PIL import Image, ImageOps, ImageEnhance, ImageFilter


class AegisOCREngine:
    """AEGIS AI - Turkish / English OCR Engine."""

    def __init__(self, tesseract_path=None):
        self.tesseract_path = (
            tesseract_path
            or shutil.which("tesseract")
            or r"C:\Program Files\Tesseract-OCR\tesseract.exe"
        )

        if not os.path.isfile(self.tesseract_path):
            raise FileNotFoundError("Tesseract OCR bulunamadı.")

        pytesseract.pytesseract.tesseract_cmd = self.tesseract_path

        self.languages = ["eng", "tur"]
        self.last_result = None

    def extract_text(self, image_path, language="eng+tur", preprocess=True):
        image_path = Path(image_path)

        if not image_path.is_file():
            raise FileNotFoundError(f"Görüntü bulunamadı: {image_path}")

        with Image.open(image_path) as source:
            image = ImageOps.exif_transpose(source).convert("RGB")

        if preprocess:
            image = ImageOps.grayscale(image)
            image = ImageEnhance.Contrast(image).enhance(1.7)
            image = image.filter(ImageFilter.SHARPEN)

        data = pytesseract.image_to_data(
            image,
            lang=language,
            config="--oem 3 --psm 3",
            output_type=pytesseract.Output.DICT
        )

        words = []
        confidences = []

        for index, word in enumerate(data["text"]):
            word = word.strip()

            try:
                confidence = float(data["conf"][index])
            except (ValueError, TypeError):
                continue

            if word and confidence >= 0:
                words.append(word)
                confidences.append(confidence)

        text = " ".join(words)

        result = {
            "success": bool(text),
            "image": str(image_path),
            "language": language,
            "text": text,
            "word_count": len(words),
            "average_confidence": (
                round(sum(confidences) / len(confidences), 2)
                if confidences else 0.0
            ),
            "engine": "Tesseract OCR 5"
        }

        self.last_result = result
        return result

    def extract_text_from_image(self, image_path):
        return self.extract_text(image_path)

    def get_status(self):
        return {
            "available": True,
            "engine": "Tesseract OCR",
            "languages": self.languages,
            "version": str(pytesseract.get_tesseract_version())
        }
