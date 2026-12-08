
from pathlib import Path
from core.ocr_security_service import OCRSecurityService


class OCRBatchAnalyzer:

    SUPPORTED_FORMATS = {
        ".png", ".jpg", ".jpeg", ".bmp", ".tif", ".tiff"
    }

    def __init__(self):
        self.service = OCRSecurityService()

    def analyze_directory(self, directory, language="eng+tur"):
        directory = Path(directory)

        if not directory.is_dir():
            raise NotADirectoryError(str(directory))

        images = sorted(
            path for path in directory.iterdir()
            if path.is_file()
            and path.suffix.lower() in self.SUPPORTED_FORMATS
        )

        results = []

        for index, image in enumerate(images, start=1):
            try:
                result = self.service.analyze_image(
                    str(image),
                    language=language
                )

                results.append({
                    "file": str(image),
                    "success": True,
                    "result": result
                })

            except Exception as error:
                results.append({
                    "file": str(image),
                    "success": False,
                    "error": str(error)
                })

        successful = [
            item for item in results if item["success"]
        ]

        high_risk = [
            item for item in successful
            if item["result"]["threat_analysis"]["risk_level"] == "HIGH"
        ]

        return {
            "directory": str(directory.resolve()),
            "total_images": len(images),
            "processed": len(successful),
            "failed": len(images) - len(successful),
            "high_risk_count": len(high_risk),
            "results": results
        }
