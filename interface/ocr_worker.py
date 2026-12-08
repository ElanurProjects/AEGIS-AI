
from PySide6.QtCore import QThread, Signal

from core.ocr_security_service import OCRSecurityService


class OCRWorker(QThread):

    completed = Signal(dict)
    failed = Signal(str)
    progress = Signal(str)

    def __init__(
        self,
        image_path,
        language="eng+tur",
        event_callback=None,
        parent=None
    ):
        super().__init__(parent)

        self.image_path = image_path
        self.language = language
        self.event_callback = event_callback
        self._cancel_requested = False

    def cancel(self):
        self._cancel_requested = True

    def run(self):
        try:
            if self._cancel_requested:
                return

            self.progress.emit("OCR motoru başlatılıyor...")

            service = OCRSecurityService(
                event_callback=self.event_callback
            )

            if self._cancel_requested:
                return

            self.progress.emit("Görüntü analiz ediliyor...")

            result = service.analyze_image(
                self.image_path,
                language=self.language
            )

            if self._cancel_requested:
                return

            self.progress.emit("Tehdit analizi tamamlandı.")

            self.completed.emit(result)

        except Exception as error:
            self.failed.emit(str(error))
