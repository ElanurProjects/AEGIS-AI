
import json
import os

from PySide6.QtCore import Signal
from PySide6.QtWidgets import (
    QMainWindow, QWidget, QVBoxLayout,
    QHBoxLayout, QLabel, QPushButton,
    QTextEdit, QFileDialog, QMessageBox,
    QProgressBar, QFrame
)

from core.visual_controller import AegisVisualController
from core.ocr_security_service import OCRSecurityService
from core.aegis_controller import controller as aegis_controller


class VisionWindow(QMainWindow):

    # OCR sonucunu Dashboard'a iletir.
    ocr_event = Signal(dict)

    def __init__(self, controller=None):
        super().__init__()

        self.controller = controller or AegisVisualController()
        self.ocr_service = OCRSecurityService()

        # AEGIS merkezi logger kullanılır.
        self.security_logger = getattr(
            aegis_controller,
            "logger",
            None
        )

        self.image_path = None
        self.report = None

        self.setWindowTitle("AEGIS AI | Vision Security Center")
        self.resize(1150, 800)
        self.setMinimumSize(950, 650)

        self.setStyleSheet("""
            QMainWindow, QWidget {
                background: #080e1b;
                color: #e2e8f0;
                font-family: Segoe UI;
            }
            QFrame#panel {
                background: #111c2e;
                border: 1px solid #24344d;
                border-radius: 10px;
            }
            QLabel#title {
                color: #38bdf8;
                font-size: 24px;
                font-weight: bold;
            }
            QLabel#heading {
                color: #38bdf8;
                font-size: 14px;
                font-weight: bold;
            }
            QTextEdit {
                background: #0b1525;
                color: #dbeafe;
                border: 1px solid #24344d;
                border-radius: 7px;
                padding: 9px;
                font-family: Consolas;
                font-size: 12px;
            }
            QPushButton {
                background: #1d4ed8;
                color: white;
                border: none;
                border-radius: 7px;
                padding: 10px 15px;
                font-weight: bold;
            }
            QPushButton:hover {
                background: #2563eb;
            }
            QPushButton:disabled {
                background: #334155;
                color: #94a3b8;
            }
        """)

        self.build_ui()

        self._log_live(
            "VISION_WINDOW_INITIALIZED",
            {
                "window": "VisionWindow",
                "ocr_service": type(self.ocr_service).__name__,
                "visual_controller": type(self.controller).__name__
            }
        )

    # ==================================================
    # CENTRAL SECURITY LOGGER
    # ==================================================

    def _log_live(
        self,
        event,
        details=None,
        severity="NORMAL"
    ):

        payload = {
            "source": "VISION",
            "module": "VISION_SECURITY",
            "details": details or {}
        }

        try:
            if self.security_logger:
                self.security_logger.log_event(
                    event_type=event,
                    severity=severity,
                    details=payload
                )
            else:
                print(
                    f"[VISION] {event} | {payload}",
                    flush=True
                )

        except Exception as exc:
            print(
                f"[VISION LOGGER ERROR] {exc}",
                flush=True
            )

    # ==================================================
    # UI
    # ==================================================

    def build_ui(self):

        central = QWidget()
        self.setCentralWidget(central)

        root = QVBoxLayout(central)
        root.setContentsMargins(22, 20, 22, 20)
        root.setSpacing(13)

        title = QLabel("VISION SECURITY CENTER")
        title.setObjectName("title")
        root.addWidget(title)

        subtitle = QLabel(
            "OCR | QR ANALYSIS | URL INSPECTION | "
            "CODE INDICATORS | ASSEMBLY DECISION"
        )
        subtitle.setStyleSheet(
            "color: #8293ad; font-weight: bold;"
        )
        root.addWidget(subtitle)

        controls = QHBoxLayout()

        self.select_button = QPushButton("SELECT IMAGE")
        self.select_button.clicked.connect(self.select_image)

        self.analyze_button = QPushButton("ANALYZE IMAGE")
        self.analyze_button.clicked.connect(self.analyze_image)
        self.analyze_button.setEnabled(False)

        self.export_button = QPushButton("EXPORT REPORT")
        self.export_button.clicked.connect(self.export_report)
        self.export_button.setEnabled(False)

        controls.addWidget(self.select_button)
        controls.addWidget(self.analyze_button)
        controls.addWidget(self.export_button)
        controls.addStretch()

        root.addLayout(controls)

        self.file_label = QLabel("No image selected.")
        self.file_label.setStyleSheet(
            "color: #94a3b8; padding: 5px;"
        )
        root.addWidget(self.file_label)

        metrics = QHBoxLayout()

        self.risk_label = self.create_metric(
            metrics, "RISK SCORE", "0%", "#fbbf24"
        )

        self.decision_label = self.create_metric(
            metrics, "PYTHON DECISION", "WAITING", "#38bdf8"
        )

        self.assembly_label = self.create_metric(
            metrics, "ASSEMBLY CONTROL", "WAITING", "#a78bfa"
        )

        self.mask_label = self.create_metric(
            metrics, "FEATURE MASK", "0000", "#22c55e"
        )

        root.addLayout(metrics)

        risk_title = QLabel("VISUAL THREAT RISK")
        risk_title.setObjectName("heading")
        root.addWidget(risk_title)

        self.risk_bar = QProgressBar()
        self.risk_bar.setRange(0, 100)
        self.risk_bar.setValue(0)
        self.risk_bar.setFormat("%p%")
        root.addWidget(self.risk_bar)

        output_row = QHBoxLayout()

        findings_panel = QFrame()
        findings_panel.setObjectName("panel")
        findings_layout = QVBoxLayout(findings_panel)

        findings_title = QLabel("SECURITY FINDINGS")
        findings_title.setObjectName("heading")
        findings_layout.addWidget(findings_title)

        self.findings_view = QTextEdit()
        self.findings_view.setReadOnly(True)
        findings_layout.addWidget(self.findings_view)

        report_panel = QFrame()
        report_panel.setObjectName("panel")
        report_layout = QVBoxLayout(report_panel)

        report_title = QLabel("TECHNICAL REPORT")
        report_title.setObjectName("heading")
        report_layout.addWidget(report_title)

        self.report_view = QTextEdit()
        self.report_view.setReadOnly(True)
        report_layout.addWidget(self.report_view)

        output_row.addWidget(findings_panel, 1)
        output_row.addWidget(report_panel, 1)

        root.addLayout(output_row)

        self.status_label = QLabel("VISION ENGINE READY")
        self.status_label.setStyleSheet(
            "color: #22c55e; font-weight: bold;"
        )
        root.addWidget(self.status_label)

    def create_metric(self, layout, heading, value, color):

        panel = QFrame()
        panel.setObjectName("panel")
        panel.setMinimumHeight(90)

        panel_layout = QVBoxLayout(panel)

        title = QLabel(heading)
        title.setStyleSheet(
            "color: #8293ad; font-size: 10px; font-weight: bold;"
        )

        number = QLabel(value)
        number.setStyleSheet(
            f"color: {color}; font-size: 18px; font-weight: bold;"
        )

        panel_layout.addWidget(title)
        panel_layout.addWidget(number)

        layout.addWidget(panel)

        return number

    # ==================================================
    # IMAGE SELECTION
    # ==================================================

    def select_image(self):

        path, _ = QFileDialog.getOpenFileName(
            self,
            "Select Security Image",
            "",
            "Images (*.png *.jpg *.jpeg *.bmp *.webp)"
        )

        if not path:
            return

        self.image_path = path
        self.report = None

        self.file_label.setText(
            f"SELECTED: {os.path.basename(path)}"
        )

        self.analyze_button.setEnabled(True)
        self.export_button.setEnabled(False)

        self.findings_view.clear()
        self.report_view.clear()

        self.status_label.setText(
            "IMAGE READY FOR ANALYSIS"
        )

        self._log_live(
            "VISION_IMAGE_SELECTED",
            {
                "file": os.path.basename(path),
                "extension": os.path.splitext(path)[1].lower()
            }
        )

    # ==================================================
    # OCR NORMALIZATION
    # ==================================================

    @staticmethod
    def normalize_ocr_result(result):

        if not isinstance(result, dict):
            return {
                "text": "",
                "risk_score": 0,
                "risk_level": "UNKNOWN",
                "findings": [],
                "urls": [],
                "raw_result": result
            }

        threat = result.get(
            "threat_analysis",
            result.get("threat", result)
        )

        if not isinstance(threat, dict):
            threat = result

        extracted = result.get(
            "ocr",
            result.get("extraction", result)
        )

        if not isinstance(extracted, dict):
            extracted = result

        text = (
            extracted.get("text")
            or extracted.get("extracted_text")
            or result.get("text")
            or result.get("extracted_text")
            or ""
        )

        return {
            "text": text,
            "risk_score": threat.get(
                "risk_score",
                result.get("risk_score", 0)
            ),
            "risk_level": threat.get(
                "risk_level",
                result.get("risk_level", "UNKNOWN")
            ),
            "findings": threat.get(
                "findings",
                result.get("findings", [])
            ),
            "urls": threat.get(
                "urls",
                result.get("urls", [])
            ),
            "raw_result": result
        }

    # ==================================================
    # OCR SECURITY LOGGING
    # ==================================================

    def log_ocr_result(self, ocr_result):

        if not isinstance(ocr_result, dict):
            return

        level = str(
            ocr_result.get("risk_level", "UNKNOWN")
        ).upper()

        severity_map = {
            "LOW": "NORMAL",
            "MEDIUM": "WARNING",
            "HIGH": "WARNING",
            "CRITICAL": "CRITICAL",
            "UNKNOWN": "NORMAL",
            "UNAVAILABLE": "WARNING"
        }

        severity = severity_map.get(
            level,
            "WARNING"
        )

        self._log_live(
            "OCR_THREAT_ANALYSIS",
            {
                "analysis_source": "OCR_INTELLIGENCE",
                "file": os.path.basename(
                    self.image_path or ""
                ),
                "risk_score": ocr_result.get(
                    "risk_score", 0
                ),
                "risk_level": level,
                "findings": ocr_result.get(
                    "findings", []
                ),
                "url_count": len(
                    ocr_result.get("urls", [])
                    if isinstance(ocr_result.get("urls"), list)
                    else []
                )
            },
            severity=severity
        )

    # ==================================================
    # IMAGE ANALYSIS
    # ==================================================

    def analyze_image(self):

        if not self.image_path:
            QMessageBox.warning(
                self,
                "Missing Image",
                "Please select an image first."
            )

            self._log_live(
                "VISION_ANALYSIS_REJECTED",
                {
                    "reason": "NO_IMAGE_SELECTED"
                },
                severity="WARNING"
            )
            return

        filename = os.path.basename(self.image_path)

        self.analyze_button.setEnabled(False)
        self.export_button.setEnabled(False)

        self.status_label.setText(
            "ANALYZING VISUAL DATA..."
        )

        self._log_live(
            "VISION_ANALYSIS_STARTED",
            {
                "file": filename
            }
        )

        try:

            visual_report = self.controller.analyze_image(
                self.image_path
            )

            if not isinstance(visual_report, dict):
                raise TypeError(
                    "Visual controller returned an invalid report."
                )

            self.report = visual_report

            self.status_label.setText(
                "RUNNING OCR INTELLIGENCE..."
            )

            try:

                # Merkezi SecurityLab: Python OCR + NASM Assembly
                security_lab = aegis_controller.get_component("security")

                if security_lab is None:
                    raise RuntimeError(
                        "Central SecurityLab component is unavailable."
                    )

                raw_ocr = security_lab.analyze_image(
                    self.image_path
                )

                ocr_result = self.normalize_ocr_result(raw_ocr)

                # Ham ve normalize edilmis OCR verilerini birlestir.
                raw_payload = raw_ocr.get("raw_result", {})
                normalized_payload = ocr_result.get("raw_result", {})

                if not isinstance(raw_payload, dict):
                    raw_payload = {}
                if not isinstance(normalized_payload, dict):
                    normalized_payload = {}

                # Bir alt katmandaki raw_result verisini de kontrol et.
                nested_payload = normalized_payload.get("raw_result", {})
                if not isinstance(nested_payload, dict):
                    nested_payload = {}

                threat_payload = (
                    raw_payload.get("threat_analysis")
                    or normalized_payload.get("threat_analysis")
                    or nested_payload.get("threat_analysis")
                    or raw_ocr.get("threat_analysis", {})
                )
                if not isinstance(threat_payload, dict):
                    threat_payload = {}

                extracted = (
                    raw_ocr.get("extracted_text")
                    or raw_payload.get("extracted_text")
                    or normalized_payload.get("extracted_text")
                    or nested_payload.get("extracted_text")
                    or ""
                )

                if not ocr_result.get("text"):
                    ocr_result["text"] = extracted

                if not ocr_result.get("findings"):
                    ocr_result["findings"] = threat_payload.get("findings", [])

                if not ocr_result.get("urls"):
                    ocr_result["urls"] = (
                        threat_payload.get("detected_urls", [])
                        or raw_ocr.get("urls", [])
                    )

                # Assembly ve Explainable AI aktarimi.
                ocr_result["assembly"] = (
                    raw_ocr.get("assembly")
                    or raw_payload.get("assembly")
                    or normalized_payload.get("assembly")
                    or nested_payload.get("assembly")
                )

                ocr_result["explainability"] = (
                    raw_ocr.get("explainability")
                    or raw_payload.get("explainability")
                    or normalized_payload.get("explainability")
                    or nested_payload.get("explainability")
                )

                ocr_result["available"] = True

                self.report["ocr_intelligence"] = ocr_result

                # Dashboard'a OCR olayını ilet.
                self.ocr_event.emit(ocr_result)

                # OCR loglama hatası analizi bozmasın.
                try:
                    self.log_ocr_result(ocr_result)

                except Exception as log_error:

                    self.report[
                        "ocr_intelligence"
                    ]["logging_error"] = str(log_error)

                    self._log_live(
                        "OCR_LOGGING_FAILED",
                        {
                            "file": filename,
                            "error": str(log_error)
                        },
                        severity="WARNING"
                    )

            except Exception as ocr_error:

                self.report["ocr_intelligence"] = {
                    "available": False,
                    "error": str(ocr_error),
                    "text": "",
                    "risk_score": 0,
                    "risk_level": "UNAVAILABLE",
                    "findings": [],
                    "urls": []
                }

                self._log_live(
                    "OCR_ANALYSIS_FAILED",
                    {
                        "file": filename,
                        "error_type": type(ocr_error).__name__,
                        "error": str(ocr_error)
                    },
                    severity="WARNING"
                )

            self.display_report(self.report)
            self.export_button.setEnabled(True)

            if self.report["ocr_intelligence"].get(
                "available", False
            ):

                self.status_label.setText(
                    "VISUAL + OCR ANALYSIS COMPLETED"
                )

            else:

                self.status_label.setText(
                    "VISUAL ANALYSIS COMPLETED - OCR UNAVAILABLE"
                )

            self._log_live(
                "VISION_ANALYSIS_COMPLETED",
                {
                    "file": filename,
                    "risk_score": self.report.get(
                        "risk_score", 0
                    ),
                    "decision": self.report.get(
                        "decision", "UNKNOWN"
                    ),
                    "ocr_available": self.report[
                        "ocr_intelligence"
                    ].get("available", False)
                }
            )

        except Exception as error:

            self.status_label.setText(
                "ANALYSIS FAILED"
            )

            self._log_live(
                "VISION_ANALYSIS_FAILED",
                {
                    "file": filename,
                    "error_type": type(error).__name__,
                    "error": str(error)
                },
                severity="WARNING"
            )

            QMessageBox.critical(
                self,
                "Vision Analysis Error",
                str(error)
            )

        finally:

            self.analyze_button.setEnabled(True)

    # ==================================================
    # REPORT DISPLAY
    # ==================================================

    def display_report(self, report):

        if not isinstance(report, dict):
            return

        try:
            risk = int(report.get("risk_score", 0))
        except (ValueError, TypeError):
            risk = 0

        risk = max(0, min(100, risk))

        decision = report.get(
            "decision",
            "UNKNOWN"
        )

        assembly = report.get(
            "assembly",
            {}
        )

        if not isinstance(assembly, dict):
            assembly = {}

        assembly_decision = assembly.get(
            "decision_name",
            assembly.get("decision", "UNKNOWN")
        )

        try:
            feature_mask = int(
                assembly.get("feature_mask", 0)
            )
        except (ValueError, TypeError):
            feature_mask = 0

        self.risk_label.setText(f"{risk}%")
        self.decision_label.setText(str(decision))
        self.assembly_label.setText(
            str(assembly_decision)
        )
        self.mask_label.setText(
            f"{feature_mask:04b}"
        )

        self.risk_bar.setValue(risk)

        findings = [
            f"FILE: {report.get('file', 'N/A')}",
            f"OCR STATUS: {report.get('ocr_status', 'N/A')}",
            f"RISK SCORE: {risk}/100",
            f"PYTHON DECISION: {decision}",
            f"ASSEMBLY DECISION: {assembly_decision}",
            f"FEATURE MASK: {feature_mask:04b}",
            "\n========== OCR INTELLIGENCE =========="
        ]

        ocr = report.get(
            "ocr_intelligence",
            {}
        )

        if isinstance(ocr, dict):

            findings.extend([
                f"OCR Risk: {ocr.get('risk_score', 0)}/100",
                f"OCR Risk Level: {ocr.get('risk_level', 'UNKNOWN')}",
                "\nEXTRACTED TEXT:",
                str(
                    ocr.get(
                        "text",
                        "No text extracted."
                    )
                ),
                "\nOCR THREAT FINDINGS:"
            ])

            ocr_findings = ocr.get(
                "findings",
                []
            )

            if isinstance(ocr_findings, (list, tuple)):
                findings.extend(
                    f"- {item}"
                    for item in ocr_findings
                )
            else:
                findings.append(
                    str(ocr_findings)
                )

            findings.append(
                "\nOCR URL INDICATORS:"
            )

            ocr_urls = ocr.get("urls", [])

            if isinstance(ocr_urls, (list, tuple)):
                for url in ocr_urls:
                    findings.append(f"- {url}")

            # EXPLAINABLE AI REPORT
            explanation = ocr.get("explainability", {})
            if not isinstance(explanation, dict) or not explanation.get("available"):
                raw_payload = ocr.get("raw_result", {})
                if isinstance(raw_payload, dict):
                    explanation = raw_payload.get("explainability", {})

                    if not isinstance(explanation, dict) or not explanation.get("available"):
                        nested_payload = raw_payload.get("raw_result", {})
                        if isinstance(nested_payload, dict):
                            explanation = nested_payload.get("explainability", {})

            if isinstance(explanation, dict) and explanation.get("available"):
                findings.append("\n========== EXPLAINABLE AI ==========")
                findings.append(
                    "AI SUMMARY: " + str(
                        explanation.get("summary", "N/A")
                    )
                )

                findings.append("\nWHY THIS DECISION:")
                findings.append(
                    str(explanation.get("decision_reason", "N/A"))
                )

                findings.append("\nACTIVE ASSEMBLY INDICATORS:")
                active_indicators = explanation.get(
                    "active_assembly_indicators", []
                )
                if active_indicators:
                    findings.extend(
                        "- " + str(item)
                        for item in active_indicators
                    )
                else:
                    findings.append("- No active indicators")

                findings.append("\nASSEMBLY REGISTER EXPLANATIONS:")
                for item in explanation.get("register_explanations", []):
                    findings.append(
                        "- {0} = {1} | {2}".format(
                            item.get("register"),
                            item.get("value"),
                            item.get("meaning")
                        )
                    )

                findings.append("\nRECOMMENDED ACTIONS:")
                findings.extend(
                    "- " + str(item)
                    for item in explanation.get(
                        "recommended_actions", []
                    )
                )

            if ocr.get("error"):
                findings.append(
                    f"OCR ERROR: {ocr.get('error')}"
                )

        else:
            findings.append(
                "OCR result unavailable."
            )

        findings.append("\nEVIDENCE:")

        evidence = report.get("evidence", [])

        if isinstance(evidence, (list, tuple)):
            for item in evidence:

                if isinstance(item, dict):
                    findings.append(
                        f"- {item.get('finding', str(item))} "
                        f"({item.get('points', 0)} points)"
                    )
                else:
                    findings.append(f"- {item}")

        code_analysis = report.get(
            "code_analysis",
            {}
        )

        if not isinstance(code_analysis, dict):
            code_analysis = {}

        findings.append("\nSUSPICIOUS COMMANDS:")

        findings.extend(
            str(item)
            for item in code_analysis.get(
                "suspicious_commands",
                []
            )
        )

        findings.append("\nCODE OBFUSCATION:")

        findings.extend(
            str(item)
            for item in code_analysis.get(
                "obfuscation_indicators",
                []
            )
        )

        findings.append("\nCREDENTIAL INDICATORS:")

        findings.extend(
            str(item)
            for item in code_analysis.get(
                "credential_harvesting_indicators",
                []
            )
        )

        findings.append("\nEXTRACTED URLS:")

        for url in report.get("urls", []):

            if isinstance(url, dict):
                findings.append(
                    f"- {url.get('url', 'N/A')} "
                    f"| HOST: {url.get('host', 'N/A')} "
                    f"| FINDINGS: {url.get('findings', [])}"
                )
            else:
                findings.append(f"- {url}")

        findings.append("\nQR CODES:")

        for qr in report.get("qr_codes", []):
            findings.append(f"- {qr}")

        self.findings_view.setPlainText(
            "\n".join(findings)
        )

        self.report_view.setPlainText(
            json.dumps(
                report,
                indent=4,
                ensure_ascii=False,
                default=str
            )
        )

    # ==================================================
    # EXPORT REPORT
    # ==================================================

    def export_report(self):

        if not self.report:
            self._log_live(
                "VISION_EXPORT_REJECTED",
                {
                    "reason": "NO_REPORT_AVAILABLE"
                },
                severity="WARNING"
            )
            return

        path, _ = QFileDialog.getSaveFileName(
            self,
            "Export Security Report",
            "aegis_vision_report.json",
            "JSON Files (*.json)"
        )

        if not path:
            return

        try:

            with open(
                path,
                "w",
                encoding="utf-8"
            ) as file:

                json.dump(
                    self.report,
                    file,
                    indent=4,
                    ensure_ascii=False,
                    default=str
                )

            self._log_live(
                "VISION_REPORT_EXPORTED",
                {
                    "file": os.path.basename(path),
                    "risk_score": self.report.get(
                        "risk_score", 0
                    )
                }
            )

            QMessageBox.information(
                self,
                "Report Exported",
                "Security report exported successfully."
            )

        except Exception as error:

            self._log_live(
                "VISION_REPORT_EXPORT_FAILED",
                {
                    "error_type": type(error).__name__,
                    "error": str(error)
                },
                severity="WARNING"
            )

            QMessageBox.critical(
                self,
                "Export Error",
                str(error)
            )

    # ==================================================
    # WINDOW CLOSE
    # ==================================================

    def closeEvent(self, event):

        self._log_live(
            "VISION_WINDOW_CLOSED",
            {
                "window": "VisionWindow",
                "image_selected": bool(self.image_path),
                "report_available": self.report is not None
            }
        )

        event.accept()
