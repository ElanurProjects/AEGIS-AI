
from pathlib import Path

from PySide6.QtWidgets import (
    QWidget, QVBoxLayout, QHBoxLayout,
    QPushButton, QLabel, QTextEdit,
    QFileDialog, QComboBox, QGroupBox
)
from PySide6.QtCore import Qt

from core.ocr_security_service import OCRSecurityService


class OCRPanel(QWidget):

    def __init__(self, event_callback=None, parent=None):
        super().__init__(parent)

        self.service = OCRSecurityService(
            event_callback=event_callback
        )

        self.image_path = None

        self.setWindowTitle("AEGIS OCR INTELLIGENCE")
        self.setMinimumSize(750, 600)

        self._build_ui()

    def _build_ui(self):
        layout = QVBoxLayout(self)

        header = QLabel("AEGIS | OCR INTELLIGENCE")
        header.setStyleSheet(
            "font-size: 22px; font-weight: bold; color: #32c5f4;"
        )

        subtitle = QLabel(
            "Image text extraction and security threat analysis"
        )

        layout.addWidget(header)
        layout.addWidget(subtitle)

        controls = QHBoxLayout()

        self.select_button = QPushButton("SELECT IMAGE")
        self.analyze_button = QPushButton("ANALYZE IMAGE")

        self.language_box = QComboBox()
        self.language_box.addItem("English + Turkish", "eng+tur")
        self.language_box.addItem("English", "eng")
        self.language_box.addItem("Turkish", "tur")

        self.select_button.clicked.connect(self.select_image)
        self.analyze_button.clicked.connect(self.analyze_image)

        controls.addWidget(self.select_button)
        controls.addWidget(self.language_box)
        controls.addWidget(self.analyze_button)

        layout.addLayout(controls)

        self.image_label = QLabel("No image selected")
        self.image_label.setAlignment(Qt.AlignmentFlag.AlignCenter)
        self.image_label.setMinimumHeight(45)

        layout.addWidget(self.image_label)

        result_group = QGroupBox("OCR OUTPUT")
        result_layout = QVBoxLayout(result_group)

        self.text_output = QTextEdit()
        self.text_output.setReadOnly(True)

        result_layout.addWidget(self.text_output)
        layout.addWidget(result_group)

        threat_group = QGroupBox("SECURITY ANALYSIS")
        threat_layout = QVBoxLayout(threat_group)

        self.risk_label = QLabel("Risk: NOT ANALYZED")
        self.risk_label.setStyleSheet(
            "font-size: 17px; font-weight: bold;"
        )

        self.details_output = QTextEdit()
        self.details_output.setReadOnly(True)
        self.details_output.setMaximumHeight(170)

        threat_layout.addWidget(self.risk_label)
        threat_layout.addWidget(self.details_output)

        layout.addWidget(threat_group)

        self.setStyleSheet("""
            QWidget {
                background-color: #07111f;
                color: #dce8f5;
            }
            QPushButton {
                background-color: #123047;
                color: white;
                padding: 10px;
                border-radius: 5px;
            }
            QPushButton:hover {
                background-color: #17618a;
            }
            QTextEdit, QGroupBox {
                border: 1px solid #25445d;
                border-radius: 5px;
            }
        """)

    def select_image(self):
        path, _ = QFileDialog.getOpenFileName(
            self,
            "Select image",
            "",
            "Images (*.png *.jpg *.jpeg *.bmp *.tif *.tiff)"
        )

        if not path:
            return

        self.image_path = path
        self.image_label.setText(Path(path).name)

    def analyze_image(self):
        if not self.image_path:
            self.risk_label.setText("Please select an image.")
            return

        self.analyze_button.setEnabled(False)
        self.risk_label.setText("Analyzing...")
        self.text_output.clear()
        self.details_output.clear()

        try:
            language = self.language_box.currentData()

            result = self.service.analyze_image(
                self.image_path,
                language=language
            )

            threat = result["threat_analysis"]

            self.text_output.setPlainText(
                result["extracted_text"] or "No text detected."
            )

            self.risk_label.setText(
                f"RISK: {threat['risk_level']} "
                f"({threat['risk_score']}/100)"
            )

            self.details_output.setPlainText(
                "\n".join(
                    f"{item['category']}: {item['indicators']}"
                    for item in threat["findings"]
                ) or "No threat indicators detected."
            )

        except Exception as error:
            self.risk_label.setText("OCR ANALYSIS ERROR")
            self.details_output.setPlainText(str(error))

        finally:
            self.analyze_button.setEnabled(True)
