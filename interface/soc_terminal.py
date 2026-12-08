
from datetime import datetime
from pprint import pformat

from PySide6.QtWidgets import (
    QDialog,
    QVBoxLayout,
    QHBoxLayout,
    QLabel,
    QPushButton,
    QPlainTextEdit,
    QFileDialog,
    QMessageBox,
)

from core.aegis_controller import controller as aegis_controller


class SOCTerminal(QDialog):

    def __init__(self, parent=None):
        super().__init__(parent)

        self.controller = aegis_controller
        self.logger = getattr(self.controller, "logger", None)

        self.setWindowTitle(
            "AEGIS AI | Security Operations Center"
        )
        self.resize(1100, 780)
        self.setMinimumSize(800, 550)

        self.event_count = 0
        self.threat_count = 0

        self.build_ui()
        self.write_header()

        self._log_live(
            "SOC_TERMINAL_INITIALIZED",
            "NORMAL",
            {"status": "READY"}
        )

    # --------------------------------------------------
    # CENTRAL SECURITY LOGGER
    # --------------------------------------------------

    def _log_live(
        self,
        event,
        severity="NORMAL",
        details=None
    ):
        payload = {
            "source": "INTEGRATED",
            "module": "SOC_TERMINAL",
            "details": details or {}
        }

        try:
            if self.logger is not None:
                self.logger.log_event(
                    event_type=event,
                    severity=severity,
                    details=payload
                )
            else:
                print(
                    f"[SOC_TERMINAL] [{severity}] "
                    f"{event} | {payload}",
                    flush=True
                )

        except Exception as error:
            print(
                f"[SOC LOGGER ERROR] {error}",
                flush=True
            )

    @staticmethod
    def _severity_from_decision(decision):
        decision = str(decision).upper()

        if decision in ("CRITICAL", "2"):
            return "CRITICAL"

        if decision in (
            "WARNING", "HIGH", "MEDIUM", "1"
        ):
            return "WARNING"

        return "NORMAL"

    @staticmethod
    def _safe_bool(value, default=False):
        if isinstance(value, bool):
            return value

        if isinstance(value, (int, float)):
            return bool(value)

        if isinstance(value, str):
            normalized = value.strip().upper()

            if normalized in (
                "TRUE", "YES", "1", "THREAT", "DETECTED"
            ):
                return True

            if normalized in (
                "FALSE", "NO", "0", "NORMAL", "SAFE"
            ):
                return False

        return default

    # --------------------------------------------------
    # UI
    # --------------------------------------------------

    def build_ui(self):

        root = QVBoxLayout(self)
        root.setContentsMargins(15, 15, 15, 15)
        root.setSpacing(10)

        header = QHBoxLayout()

        title = QLabel("AEGIS AI // CYBER DEFENSE MONITOR")
        title.setStyleSheet(
            "font-size:20px;font-weight:900;color:#38bdf8;"
        )

        self.status_label = QLabel("● WAITING FOR EVENTS")
        self.status_label.setStyleSheet(
            "color:#22c55e;font-weight:bold;"
        )

        header.addWidget(title)
        header.addStretch()
        header.addWidget(self.status_label)

        root.addLayout(header)

        self.output = QPlainTextEdit()
        self.output.setReadOnly(True)
        self.output.setMaximumBlockCount(5000)

        self.output.setStyleSheet("""
            QPlainTextEdit {
                background-color: #020617;
                color: #cbd5e1;
                border: 1px solid #1e3a5f;
                padding: 12px;
                font-family: Consolas;
                font-size: 12px;
                selection-background-color: #1d4ed8;
            }
        """)

        root.addWidget(self.output)

        self.counter_label = QLabel(
            "ANALYZED EVENTS: 0     DETECTED THREATS: 0"
        )
        self.counter_label.setStyleSheet(
            "color:#94a3b8;font-weight:bold;"
        )

        root.addWidget(self.counter_label)

        controls = QHBoxLayout()

        clear_button = QPushButton("CLEAR TERMINAL")
        clear_button.clicked.connect(self.clear_terminal)

        export_button = QPushButton("EXPORT LOG")
        export_button.clicked.connect(self.export_log)

        close_button = QPushButton("CLOSE")
        close_button.clicked.connect(self.close)

        controls.addWidget(clear_button)
        controls.addWidget(export_button)
        controls.addStretch()
        controls.addWidget(close_button)

        root.addLayout(controls)

        self.setStyleSheet("""
            QDialog {
                background-color: #080e1b;
                color: #e2e8f0;
            }

            QPushButton {
                background-color: #1d4ed8;
                color: white;
                border: none;
                border-radius: 5px;
                padding: 9px 14px;
                font-weight: bold;
            }

            QPushButton:hover {
                background-color: #2563eb;
            }
        """)

    # --------------------------------------------------
    # HEADER
    # --------------------------------------------------

    def write_header(self):

        self.write_line(
            "AEGIS AI - ASSEMBLY CYBER DEFENSE SYSTEM",
            "SYSTEM"
        )

        self.write_line(
            "CISC x86-64 Assembly Engine",
            "ASSEMBLY"
        )

        self.write_line(
            "AI Anomaly Detection Engine",
            "AI ENGINE"
        )

        self.write_line(
            "Network Security Monitoring",
            "NETWORK"
        )

        self.write_line(
            "Vision Security Module",
            "VISION"
        )

        self.write_line(
            "OCR Threat Intelligence",
            "OCR"
        )

        self.write_line(
            "Architecture Register / Memory / Bus / Pipeline Model",
            "ARCHITECTURE"
        )

        self.write_line(
            "Waiting for actual LIVE, LAB or OCR analysis events...",
            "SYSTEM"
        )

        self.write_line("=" * 85, "SYSTEM")

    # --------------------------------------------------
    # TERMINAL OUTPUT
    # --------------------------------------------------

    def write_line(self, message, category="INFO"):

        timestamp = datetime.now().strftime(
            "%H:%M:%S.%f"
        )[:-3]

        line = (
            f"[{timestamp}] "
            f"[{str(category).upper():12}] "
            f"{message}"
        )

        self.output.appendPlainText(line)

    def section(self, title):

        self.write_line("")
        self.write_line("=" * 75, "SECTION")
        self.write_line(title, "SECTION")
        self.write_line("=" * 75, "SECTION")

    def clear_terminal(self):

        self.output.clear()
        self.event_count = 0
        self.threat_count = 0

        self.counter_label.setText(
            "ANALYZED EVENTS: 0     DETECTED THREATS: 0"
        )

        self.status_label.setText(
            "● WAITING FOR EVENTS"
        )
        self.status_label.setStyleSheet(
            "color:#22c55e;font-weight:bold;"
        )

        self.write_header()

        self._log_live(
            "SOC_TERMINAL_CLEARED",
            "NORMAL",
            {"action": "CLEAR_TERMINAL"}
        )

    # --------------------------------------------------
    # SAFE DATA HELPERS
    # --------------------------------------------------

    @staticmethod
    def get_value(data, *keys, default="UNKNOWN"):

        if not isinstance(data, dict):
            return default

        for key in keys:
            value = data.get(key)

            if value is not None:
                return value

        return default

    @staticmethod
    def format_mask(mask):

        try:
            return f"{int(mask):04b}"
        except (ValueError, TypeError):
            return str(mask)

    @staticmethod
    def decision_name(value):

        mapping = {
            0: "NORMAL",
            1: "WARNING",
            2: "CRITICAL",
            "0": "NORMAL",
            "1": "WARNING",
            "2": "CRITICAL",
        }

        return mapping.get(value, str(value).upper())

    def print_dict(self, title, data):

        if not isinstance(data, dict):
            self.write_line(
                f"{title}: {data}",
                "ARCHITECTURE"
            )
            return

        self.write_line(title, "ARCHITECTURE")

        if not data:
            self.write_line(
                "No data available.",
                "ARCHITECTURE"
            )
            return

        formatted = pformat(
            data,
            width=100,
            sort_dicts=False
        )

        for line in formatted.splitlines():
            self.write_line(line, "ARCHITECTURE")

    # --------------------------------------------------
    # EVENT COUNTER
    # --------------------------------------------------

    def update_counters(self):

        self.counter_label.setText(
            f"ANALYZED EVENTS: {self.event_count}     "
            f"DETECTED THREATS: {self.threat_count}"
        )

    # --------------------------------------------------
    # ACTUAL ANALYSIS EVENT
    # --------------------------------------------------

    def process_event(self, result, source="LIVE"):

        try:
            if not isinstance(result, dict):
                self.write_line(
                    "Invalid analysis report received.",
                    "ERROR"
                )

                self._log_live(
                    "SOC_INVALID_ANALYSIS_REPORT",
                    "WARNING",
                    {"received_type": type(result).__name__}
                )
                return

            packet = result.get("packet", result)

            if not isinstance(packet, dict):
                packet = {}

            assembly = result.get("assembly", {})
            ai = result.get("ai", {})
            architecture = result.get("architecture", {})

            if not isinstance(assembly, dict):
                assembly = {}

            if not isinstance(ai, dict):
                ai = {}

            if not isinstance(architecture, dict):
                architecture = {}

            source = str(source).upper()

            if source not in ("LIVE", "LAB", "VISION", "INTEGRATED"):
                source = "INTEGRATED"

            self.event_count += 1

            raw_decision = result.get(
                "decision_name",
                result.get(
                    "decision",
                    assembly.get("decision", "UNKNOWN")
                )
            )

            decision = self.decision_name(raw_decision)

            risk = result.get(
                "combined_risk",
                result.get(
                    "risk_score",
                    assembly.get("risk_score", 0)
                )
            )

            try:
                risk = float(risk)
            except (ValueError, TypeError):
                risk = 0.0

            is_threat = self._safe_bool(
                result.get("is_threat"),
                decision in ("WARNING", "CRITICAL")
            )

            if is_threat:
                self.threat_count += 1

            self.section(
                f"ANALYSIS EVENT #{self.event_count} - {source}"
            )

            self.write_line(
                f"Event Time: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}",
                "SYSTEM"
            )

            self.write_line(
                f"Analysis Source: {source}",
                "NETWORK"
            )

            # NETWORK

            self.section("NETWORK PACKET INFORMATION")

            source_ip = self.get_value(
                packet, "source_ip", "src_ip"
            )

            destination_ip = self.get_value(
                packet, "destination_ip", "dst_ip"
            )

            protocol = self.get_value(
                packet, "protocol"
            )

            destination_port = self.get_value(
                packet,
                "destination_port",
                "dst_port",
                default=0
            )

            packet_size = self.get_value(
                packet,
                "packet_size",
                default=0
            )

            packet_rate = self.get_value(
                packet,
                "packet_rate",
                default=0
            )

            self.write_line(
                f"Source IP       : {source_ip}",
                "NETWORK"
            )

            self.write_line(
                f"Destination IP  : {destination_ip}",
                "NETWORK"
            )

            self.write_line(
                f"Protocol        : {protocol}",
                "NETWORK"
            )

            self.write_line(
                f"Destination Port: {destination_port}",
                "NETWORK"
            )

            self.write_line(
                f"Packet Size     : {packet_size} bytes",
                "NETWORK"
            )

            self.write_line(
                f"Packet Rate     : {packet_rate}",
                "NETWORK"
            )

            # ASSEMBLY

            self.section("CISC x86-64 ASSEMBLY EXECUTION")

            feature_mask = assembly.get(
                "feature_mask",
                packet.get("feature_mask", 0)
            )

            self.write_line(
                "Assembly Engine: EXECUTED",
                "ASSEMBLY"
            )

            self.write_line(
                f"Feature Mask: {self.format_mask(feature_mask)}",
                "ASSEMBLY"
            )

            self.write_line(
                f"Assembly Decision: "
                f"{self.decision_name(assembly.get('decision', 'UNKNOWN'))}",
                "ASSEMBLY"
            )

            assembly_risk = assembly.get(
                "risk_score",
                assembly.get("risk", "N/A")
            )

            self.write_line(
                f"Assembly Risk: {assembly_risk}",
                "ASSEMBLY"
            )

            # REGISTERS

            self.section("CPU REGISTER MODEL")

            registers = architecture.get(
                "registers",
                architecture.get("register_state", {})
            )

            if isinstance(registers, dict) and registers:

                for register, value in registers.items():
                    self.write_line(
                        f"{register:<10} = {value}",
                        "REGISTER"
                    )

            else:
                self.write_line(
                    "Register snapshot not included in this report.",
                    "REGISTER"
                )

            # CONTROL UNIT

            self.section("CONTROL UNIT")

            self.write_line(
                f"Feature Mask: {self.format_mask(feature_mask)}",
                "CONTROL UNIT"
            )

            self.write_line(
                f"Control Decision: {decision}",
                "CONTROL UNIT"
            )

            # AI

            self.section("AI ANOMALY DETECTION")

            self.write_line(
                f"AI Status: {ai.get('status', 'UNKNOWN')}",
                "AI ENGINE"
            )

            self.write_line(
                f"Anomaly Score: {ai.get('anomaly_score', 'N/A')}",
                "AI ENGINE"
            )

            self.write_line(
                f"AI Explanation: {ai.get('explanation', 'No explanation supplied.')}",
                "AI ENGINE"
            )

            # ARCHITECTURE

            self.section("COMPUTER ARCHITECTURE EXECUTION")

            for component in (
                "memory",
                "bus",
                "pipeline"
            ):

                component_data = architecture.get(component)

                if component_data is not None:
                    self.print_dict(
                        component.upper(),
                        component_data
                    )

            # FINAL DECISION

            self.section("AEGIS FINAL SECURITY DECISION")

            self.write_line(
                f"Combined Risk: {risk:.1f}%",
                "RISK ENGINE"
            )

            self.write_line(
                f"Threat Detected: {'YES' if is_threat else 'NO'}",
                "DETECTION"
            )

            self.write_line(
                f"FINAL DECISION: {decision}",
                "AEGIS"
            )

            explanations = result.get(
                "explanations",
                packet.get("explanations", [])
            )

            if explanations:
                self.write_line(
                    "Detection Evidence:",
                    "EVIDENCE"
                )

                if isinstance(explanations, (list, tuple)):
                    for evidence in explanations:
                        self.write_line(
                            str(evidence),
                            "EVIDENCE"
                        )
                else:
                    self.write_line(
                        str(explanations),
                        "EVIDENCE"
                    )

            self.write_line(
                "Analysis event completed.",
                "SYSTEM"
            )

            self.write_line("-" * 85, "SYSTEM")

            self.update_counters()
            self.update_status(decision)

            # CENTRAL SECURITY HISTORY

            self._log_live(
                "SOC_ANALYSIS_EVENT",
                self._severity_from_decision(decision),
                {
                    "analysis_source": source,
                    "decision": decision,
                    "risk_score": risk,
                    "is_threat": is_threat,
                    "event_number": self.event_count,
                    "source_ip": str(source_ip),
                    "destination_ip": str(destination_ip),
                    "protocol": str(protocol)
                }
            )

        except Exception as error:

            self.write_line(
                f"Terminal processing error: {error}",
                "ERROR"
            )

            self._log_live(
                "SOC_ANALYSIS_PROCESSING_ERROR",
                "WARNING",
                {"error": str(error)}
            )

    # --------------------------------------------------
    # OCR EVENT
    # --------------------------------------------------

    def process_ocr_event(self, result):

        try:

            if not isinstance(result, dict):
                self.write_line(
                    "Invalid OCR event received.",
                    "ERROR"
                )

                self._log_live(
                    "SOC_INVALID_OCR_REPORT",
                    "WARNING",
                    {"received_type": type(result).__name__}
                )
                return

            self.event_count += 1

            try:
                risk = float(
                    result.get("risk_score", 0)
                )
            except (ValueError, TypeError):
                risk = 0.0

            level = str(
                result.get("risk_level", "UNKNOWN")
            ).upper()

            is_threat = level in (
                "MEDIUM",
                "HIGH",
                "CRITICAL"
            )

            if is_threat:
                self.threat_count += 1

            self.section(
                f"OCR SECURITY EVENT #{self.event_count}"
            )

            self.write_line(
                f"Event Time: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}",
                "SYSTEM"
            )

            self.write_line(
                "Analysis Source: OCR INTELLIGENCE",
                "OCR"
            )

            self.write_line(
                f"Image: {result.get('file', 'N/A')}",
                "OCR"
            )

            self.section("OCR THREAT ASSESSMENT")

            self.write_line(
                f"OCR Risk Score: {risk:.1f}/100",
                "RISK ENGINE"
            )

            self.write_line(
                f"OCR Risk Level: {level}",
                "DETECTION"
            )

            self.write_line(
                f"Threat Detected: {'YES' if is_threat else 'NO'}",
                "DETECTION"
            )

            self.section("EXTRACTED TEXT")

            extracted_text = result.get(
                "text",
                result.get("extracted_text", "")
            )

            self.write_line(
                extracted_text or "No text extracted.",
                "OCR"
            )

            self.section("OCR THREAT FINDINGS")

            findings = result.get("findings", [])

            if isinstance(findings, (list, tuple)):

                if findings:
                    for finding in findings:
                        self.write_line(
                            str(finding),
                            "WARNING"
                        )
                else:
                    self.write_line(
                        "No suspicious indicators detected.",
                        "INFO"
                    )

            else:
                self.write_line(
                    str(findings),
                    "WARNING"
                )

            self.section("OCR URL INDICATORS")

            urls = result.get("urls", [])

            if isinstance(urls, (list, tuple)) and urls:

                for url in urls:
                    self.write_line(
                        str(url),
                        "URL ANALYSIS"
                    )

            else:
                self.write_line(
                    "No URL indicators supplied.",
                    "INFO"
                )

            self.write_line(
                "OCR analysis event completed.",
                "SYSTEM"
            )

            self.write_line("-" * 85, "SYSTEM")

            self.update_counters()

            if level == "CRITICAL":
                self.update_status("CRITICAL")

            elif level in ("HIGH", "MEDIUM"):
                self.update_status("WARNING")

            else:
                self.update_status("NORMAL")

            # CENTRAL SECURITY HISTORY

            severity = self._severity_from_decision(level)

            self._log_live(
                "SOC_OCR_SECURITY_EVENT",
                severity,
                {
                    "risk_score": risk,
                    "risk_level": level,
                    "is_threat": is_threat,
                    "event_number": self.event_count,
                    "file": str(result.get("file", "N/A")),
                    "finding_count": (
                        len(findings)
                        if isinstance(findings, (list, tuple))
                        else 1 if findings else 0
                    ),
                    "url_count": (
                        len(urls)
                        if isinstance(urls, (list, tuple))
                        else 0
                    )
                }
            )

        except Exception as error:

            self.write_line(
                f"OCR event processing error: {error}",
                "ERROR"
            )

            self._log_live(
                "SOC_OCR_PROCESSING_ERROR",
                "WARNING",
                {"error": str(error)}
            )

    # --------------------------------------------------
    # STATUS
    # --------------------------------------------------

    def update_status(self, decision):

        decision = str(decision).upper()

        if decision in ("CRITICAL", "2"):

            self.status_label.setText(
                "● CRITICAL THREAT"
            )

            self.status_label.setStyleSheet(
                "color:#ef4444;font-weight:bold;"
            )

        elif decision in ("WARNING", "HIGH", "MEDIUM", "1"):

            self.status_label.setText(
                "● WARNING DETECTED"
            )

            self.status_label.setStyleSheet(
                "color:#f59e0b;font-weight:bold;"
            )

        else:

            self.status_label.setText(
                "● ANALYSIS COMPLETED"
            )

            self.status_label.setStyleSheet(
                "color:#22c55e;font-weight:bold;"
            )

    # --------------------------------------------------
    # EXPORT
    # --------------------------------------------------

    def export_log(self):

        path, _ = QFileDialog.getSaveFileName(
            self,
            "Export AEGIS SOC Log",
            "aegis_soc_terminal.log",
            "Log Files (*.log);;Text Files (*.txt)"
        )

        if not path:
            return

        try:
            with open(
                path,
                "w",
                encoding="utf-8"
            ) as file:

                file.write(
                    self.output.toPlainText()
                )

            self._log_live(
                "SOC_LOG_EXPORTED",
                "NORMAL",
                {
                    "file": path,
                    "event_count": self.event_count,
                    "threat_count": self.threat_count
                }
            )

            QMessageBox.information(
                self,
                "AEGIS AI",
                "SOC log exported successfully."
            )

        except OSError as error:

            self._log_live(
                "SOC_LOG_EXPORT_FAILED",
                "WARNING",
                {
                    "file": path,
                    "error": str(error)
                }
            )

            QMessageBox.critical(
                self,
                "Export Error",
                str(error)
            )

    # --------------------------------------------------
    # CLOSE
    # --------------------------------------------------

    def closeEvent(self, event):

        self._log_live(
            "SOC_TERMINAL_CLOSED",
            "NORMAL",
            {
                "event_count": self.event_count,
                "threat_count": self.threat_count
            }
        )

        event.accept()
