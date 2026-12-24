import re

import sys
import json
from datetime import datetime

from PySide6.QtWidgets import (
    QApplication,
    QMainWindow,
    QWidget,
    QVBoxLayout,
    QHBoxLayout,
    QGridLayout,
    QLabel,
    QPushButton,
    QFrame,
    QTableWidget,
    QTableWidgetItem,
    QHeaderView,
    QComboBox,
    QMessageBox,
    QDialog,
    QPlainTextEdit,
    QTabWidget,
    QLineEdit,
)
from PySide6.QtCore import Qt, QTimer, QObject, Signal
from PySide6.QtGui import QColor

from core.aegis_controller import controller
from core.desktop_module_registry import DesktopModuleRegistry
from interface.desktop_status_panel import DesktopStatusPanel
from core.visual_controller import AegisVisualController
from core.network_capture import AegisNetworkCapture
from core.lab_scenarios import AegisLabScenarios

from interface.vision_window import VisionWindow
from interface.architecture_window import ArchitectureWindow
from interface.soc_terminal import SOCTerminal
from interface.security_history import SecurityHistory
from interface.digital_logic_window import DigitalLogicWindow
from interface.benchmark_window import BenchmarkWindow
from interface.system_self_test_window import SystemSelfTestWindow

from ai_engine.ai_intelligence_lab import (
    LearningMethods,
    NeuralArchitectureLab,
    ModelAdaptationLab,
    MultiAgentSystem,
)


class CaptureBridge(QObject):
    packet_received = Signal(dict)
    error_received = Signal(str)


# ============================================================
# AI INTELLIGENCE WINDOW
# ============================================================

class AIIntelligenceWindow(QDialog):

    def __init__(self, parent=None, logger=None):
        super().__init__(parent)

        self.logger = logger

        self.setWindowTitle(
            "AEGIS AI | AI Intelligence Laboratory"
        )
        self.resize(980, 720)

        self.learning = LearningMethods()
        self.agents = MultiAgentSystem()

        root = QVBoxLayout(self)

        heading = QLabel("AI INTELLIGENCE LABORATORY")
        heading.setStyleSheet(
            "font-size:22px;font-weight:900;color:#38bdf8;padding:6px;"
        )
        root.addWidget(heading)

        subtitle = QLabel(
            "CLASSIFICATION • MODEL ARCHITECTURES • ATTENTION • "
            "MULTI-AGENT • ADAPTATION"
        )
        subtitle.setStyleSheet("color:#94a3b8;font-size:10px;")
        root.addWidget(subtitle)

        self.tabs = QTabWidget()
        root.addWidget(self.tabs)

        # LEARNING TAB

        learning_tab = QWidget()
        learning_layout = QVBoxLayout(learning_tab)

        learning_layout.addWidget(
            QLabel("Metin sınıflandırma")
        )

        self.learning_input = QLineEdit()
        self.learning_input.setPlaceholderText(
            "Örnek: suspicious malware detected in network traffic"
        )
        learning_layout.addWidget(self.learning_input)

        learning_buttons = QHBoxLayout()

        zero_button = QPushButton("ZERO-SHOT")
        zero_button.clicked.connect(self.run_zero_shot)
        learning_buttons.addWidget(zero_button)

        self.example_input = QLineEdit()
        self.example_input.setPlaceholderText(
            "One-shot örneği: security: malware detected"
        )
        learning_layout.addWidget(self.example_input)

        one_button = QPushButton("ONE-SHOT")
        one_button.clicked.connect(self.run_one_shot)
        learning_buttons.addWidget(one_button)

        few_button = QPushButton("FEW-SHOT")
        few_button.clicked.connect(self.run_few_shot)
        learning_buttons.addWidget(few_button)

        learning_layout.addLayout(learning_buttons)

        self.learning_output = QPlainTextEdit()
        self.learning_output.setReadOnly(True)
        self.learning_output.setPlaceholderText(
            "Sınıflandırma sonucu burada gösterilir."
        )
        learning_layout.addWidget(self.learning_output)

        self.tabs.addTab(learning_tab, "LEARNING")

        # ARCHITECTURE TAB

        architecture_tab = QWidget()
        architecture_layout = QVBoxLayout(architecture_tab)

        architecture_text = QPlainTextEdit()
        architecture_text.setReadOnly(True)
        architecture_text.setPlainText(
            self.format_result(NeuralArchitectureLab.compare())
        )

        architecture_layout.addWidget(architecture_text)
        self.tabs.addTab(architecture_tab, "ARCHITECTURES")

        # ATTENTION TAB

        attention_tab = QWidget()
        attention_layout = QVBoxLayout(attention_tab)

        attention_text = QPlainTextEdit()
        attention_text.setReadOnly(True)
        attention_text.setPlainText(
            self.format_result(
                NeuralArchitectureLab.explain_attention()
            )
        )

        attention_layout.addWidget(attention_text)
        self.tabs.addTab(attention_tab, "ATTENTION")

        # MULTI-AGENT TAB

        agents_tab = QWidget()
        agents_layout = QVBoxLayout(agents_tab)

        agents_layout.addWidget(QLabel("Görev dağıtımı"))

        self.agent_input = QLineEdit()
        self.agent_input.setPlaceholderText(
            "Örnek: Analyze suspicious network traffic"
        )
        agents_layout.addWidget(self.agent_input)

        agent_button = QPushButton("DISPATCH TASK")
        agent_button.clicked.connect(self.run_agents)
        agents_layout.addWidget(agent_button)

        self.agent_output = QPlainTextEdit()
        self.agent_output.setReadOnly(True)
        agents_layout.addWidget(self.agent_output)

        agents_layout.addWidget(
            QLabel(
                "Not: Mevcut ajanlar görev yönlendirme demosudur; "
                "harici LLM çalıştırmaz."
            )
        )

        self.tabs.addTab(agents_tab, "MULTI-AGENT")

        # ADAPTATION TAB

        adaptation_tab = QWidget()
        adaptation_layout = QVBoxLayout(adaptation_tab)

        adaptation_output = QPlainTextEdit()
        adaptation_output.setReadOnly(True)
        adaptation_output.setPlainText(
            self.format_result(ModelAdaptationLab.compare())
            + "\n\n"
            + "FINE-TUNING DURUMU\n"
            + "Bu projedeki demo veri kümesini doğrular; "
            "gerçek model ağırlıklarını eğitmez."
        )

        adaptation_layout.addWidget(adaptation_output)
        self.tabs.addTab(adaptation_tab, "ADAPTATION")

        close_button = QPushButton("CLOSE")
        close_button.clicked.connect(self.close)
        root.addWidget(close_button)

        self.tabs.currentChanged.connect(
            self.on_tab_changed
        )

        self.setStyleSheet("""
            QDialog, QWidget {
                background:#080e1b;
                color:#e2e8f0;
                font-family:Segoe UI;
            }
            QTabWidget::pane {
                border:1px solid #24364f;
                background:#111c2e;
            }
            QTabBar::tab {
                background:#17243a;
                color:#cbd5e1;
                padding:10px 16px;
                margin-right:2px;
            }
            QTabBar::tab:selected {
                background:#1d4ed8;
                color:white;
            }
            QLineEdit, QPlainTextEdit {
                background:#050b14;
                color:#e2e8f0;
                border:1px solid #24364f;
                border-radius:5px;
                padding:8px;
            }
            QPushButton {
                background:#1d4ed8;
                color:white;
                border:0;
                border-radius:5px;
                padding:9px 14px;
                font-weight:bold;
            }
            QPushButton:hover {
                background:#2563eb;
            }
        """)

        self.log_event(
            "AI_INTELLIGENCE_WINDOW_INITIALIZED"
        )

        self.on_tab_changed(self.tabs.currentIndex())

    @staticmethod
    def format_result(value):
        return json.dumps(
            value,
            indent=4,
            ensure_ascii=False,
            default=str
        )

    def log_event(
        self,
        event,
        details=None,
        severity="NORMAL"
    ):
        payload = {
            "source": "LAB",
            "module": "AI_INTELLIGENCE",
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
                    f"[AEGIS AI LAB] {event} | {details}",
                    flush=True
                )

        except Exception as error:
            print(
                f"[AEGIS AI LOG ERROR] {error}",
                flush=True
            )

    def on_tab_changed(self, index):
        if index < 0:
            return

        self.log_event(
            "AI_LAB_TAB_OPENED",
            {
                "tab": self.tabs.tabText(index),
                "index": index
            }
        )

    def run_zero_shot(self):
        text = self.learning_input.text().strip()

        if not text:
            self.learning_output.setPlainText(
                "Lütfen analiz edilecek metni girin."
            )

            self.log_event(
                "ZERO_SHOT_REJECTED",
                {"reason": "Empty input"},
                "WARNING"
            )
            return

        try:
            result = self.learning.zero_shot(text)

            self.learning_output.setPlainText(
                self.format_result(result)
            )

            self.log_event(
                "ZERO_SHOT_COMPLETED",
                {
                    "input": text,
                    "result": result
                }
            )

        except Exception as error:
            self.learning_output.setPlainText(
                f"AI LAB ERROR\n\n{error}"
            )

            self.log_event(
                "ZERO_SHOT_FAILED",
                {"error": str(error)},
                "WARNING"
            )

    def run_one_shot(self):
        text = self.learning_input.text().strip()
        example = self.example_input.text().strip()

        if not text or not example:
            self.learning_output.setPlainText(
                "One-shot için analiz metni ve bir örnek girin."
            )

            self.log_event(
                "ONE_SHOT_REJECTED",
                {"reason": "Missing input or example"},
                "WARNING"
            )
            return

        try:
            result = self.learning.one_shot(
                text,
                example
            )

            self.learning_output.setPlainText(
                self.format_result(result)
            )

            self.log_event(
                "ONE_SHOT_COMPLETED",
                {
                    "input": text,
                    "example": example,
                    "result": result
                }
            )

        except Exception as error:
            self.learning_output.setPlainText(
                f"AI LAB ERROR\n\n{error}"
            )

            self.log_event(
                "ONE_SHOT_FAILED",
                {"error": str(error)},
                "WARNING"
            )

    def run_few_shot(self):
        text = self.learning_input.text().strip()
        example = self.example_input.text().strip()

        if not text or not example:
            self.learning_output.setPlainText(
                "Few-shot için analiz metni ve en az bir örnek girin."
            )

            self.log_event(
                "FEW_SHOT_REJECTED",
                {"reason": "Missing input or example"},
                "WARNING"
            )
            return

        try:
            result = self.learning.few_shot(
                text,
                [example]
            )

            self.learning_output.setPlainText(
                self.format_result(result)
            )

            self.log_event(
                "FEW_SHOT_COMPLETED",
                {
                    "input": text,
                    "example": example,
                    "result": result
                }
            )

        except Exception as error:
            self.learning_output.setPlainText(
                f"AI LAB ERROR\n\n{error}"
            )

            self.log_event(
                "FEW_SHOT_FAILED",
                {"error": str(error)},
                "WARNING"
            )

    def run_agents(self):
        task = self.agent_input.text().strip()

        if not task:
            self.agent_output.setPlainText(
                "Lütfen ajanlara bir görev girin."
            )

            self.log_event(
                "AGENT_TASK_REJECTED",
                {"reason": "Empty task"},
                "WARNING"
            )
            return

        try:
            result = self.agents.dispatch(task)

            self.agent_output.setPlainText(
                self.format_result(result)
            )

            self.log_event(
                "MULTI_AGENT_TASK_COMPLETED",
                {
                    "task": task,
                    "result": result
                }
            )

        except Exception as error:
            self.agent_output.setPlainText(
                f"AGENT LAB ERROR\n\n{error}"
            )

            self.log_event(
                "MULTI_AGENT_TASK_FAILED",
                {"error": str(error)},
                "WARNING"
            )

    def closeEvent(self, event):
        self.log_event(
            "AI_INTELLIGENCE_WINDOW_CLOSED"
        )
        event.accept()


# ============================================================
# DASHBOARD WINDOW
# ============================================================

class DashboardWindow(QMainWindow):

    def __init__(self):
        super().__init__()

        self.setWindowTitle(
            "AEGIS AI | Advanced Integrated Computing & Security Platform"
        )
        self.resize(1700, 1050)
        self.setMinimumSize(1100, 700)

        self.controller = controller
        self.logger = getattr(
            self.controller,
            "logger",
            None
        )

        self.monitor = (
            getattr(self.controller, "monitor", None)
            or getattr(self.controller, "system_monitor", None)
        )

        try:
            self.visual_controller = AegisVisualController(
                monitor=self.monitor
            )
        except TypeError:
            self.visual_controller = AegisVisualController()

        self.vision_window = None
        self.architecture_window = None
        self.soc_terminal = None
        self.history_window = None
        self.laboratory_window = None
        self.digital_logic_window = None
        self.ai_intelligence_window = None
        self.benchmark_window = None
        self.system_self_test_window = None

        self.capture = None
        self.capture_running = False

        self.capture_bridge = CaptureBridge()
        self.capture_bridge.packet_received.connect(
            self.process_live_packet
        )
        self.capture_bridge.error_received.connect(
            self.show_capture_error
        )

        self.total_packets = 0
        self.detected_threats = 0
        self.current_risk = 0
        self.assembly_executions = 0

        self.desktop_module_registry = DesktopModuleRegistry()
        self.desktop_status_window = None
        self.build_ui()
        self.initialize_capture()

        self.stats_timer = QTimer(self)
        self.stats_timer.timeout.connect(
            self.update_capture_statistics
        )
        self.stats_timer.start(1000)

        self.unified_timer = QTimer(self)
        self.unified_timer.timeout.connect(
            self.refresh_unified_monitor
        )
        self.unified_timer.start(2000)

        self.statusBar().showMessage(
            "AEGIS AI ready | x86-64 Assembly | AI Engine | Computing Labs"
        )

        self.log_event(
            "DASHBOARD",
            "DASHBOARD_INITIALIZED",
            {
                "monitor_available": self.monitor is not None,
                "logger_available": self.logger is not None
            }
        )

    # =========================================================
    # CENTRAL LOGGER
    # =========================================================

    def append_central_event(
        self,
        line,
        module="GENERAL",
        severity="NORMAL"
    ):
        if not hasattr(self, "_central_event_items"):
            self._central_event_items = []

        module = str(module).upper()
        severity = str(severity).upper()

        self._central_event_items.append({
            "line": str(line),
            "module": module,
            "severity": severity
        })

        self._central_event_items = self._central_event_items[-1000:]

        if hasattr(self, "event_module_filter"):
            choices = [
                self.event_module_filter.itemText(i).upper()
                for i in range(self.event_module_filter.count())
            ]

            if module not in choices:
                self.event_module_filter.addItem(module)

        self.filter_central_events()

    def filter_central_events(self, *_):
        if not hasattr(self, "event_console"):
            return

        severity_filter = (
            self.event_severity_filter.currentText()
            if hasattr(self, "event_severity_filter")
            else "ALL SEVERITIES"
        )

        module_filter = (
            self.event_module_filter.currentText()
            if hasattr(self, "event_module_filter")
            else "ALL MODULES"
        )

        visible = []

        for item in getattr(self, "_central_event_items", []):
            if (
                severity_filter != "ALL SEVERITIES"
                and item["severity"] != severity_filter
            ):
                continue

            if (
                module_filter != "ALL MODULES"
                and item["module"] != module_filter
            ):
                continue

            visible.append(item["line"])

        self.event_console.setPlainText("\\n".join(visible))

        scrollbar = self.event_console.verticalScrollBar()
        scrollbar.setValue(scrollbar.maximum())

    def clear_central_events(self):
        self._central_event_items = []
        self.event_console.clear()

    def log_event(
        self,
        module,
        event,
        details=None,
        severity="NORMAL"
    ):
        payload = {
            "source": "LAB",
            "module": str(module).upper(),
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
                    f"[AEGIS LIVE] [{module}] {event} | {details}",
                    flush=True
                )

        except Exception as error:
            print(
                f"[AEGIS LOG ERROR] [{module}] {error}",
                flush=True
            )

        # CENTRAL GUI EVENT STREAM
        # These events already have a dedicated detailed SOC line.
        dedicated_events = {
            "PACKET_ANALYSIS_COMPLETED",
            "OCR_EVENT_TRANSFERRED_TO_SOC",
            "LABORATORY_EXECUTION_COMPLETED",
        }

        if (
            hasattr(self, "event_console")
            and str(event).upper() not in dedicated_events
        ):
            from datetime import datetime

            timestamp = datetime.now().strftime("%H:%M:%S")
            line = (
                f"[{timestamp}] [{str(severity).upper()}] "
                f"[{str(module).upper()}] {str(event)}"
            )

            self.append_central_event(
                line,
                module=module,
                severity=severity
            )

            document = self.event_console.document()
            while document.blockCount() > 250:
                cursor = self.event_console.textCursor()
                cursor.movePosition(cursor.MoveOperation.Start)
                cursor.select(cursor.SelectionType.BlockUnderCursor)
                cursor.removeSelectedText()
                cursor.deleteChar()

            scrollbar = self.event_console.verticalScrollBar()
            scrollbar.setValue(scrollbar.maximum())

    # MAIN UI
    # =========================================================

    def build_ui(self):

        from PySide6.QtWidgets import QScrollArea

        scroll = QScrollArea()
        scroll.setWidgetResizable(True)
        scroll.setFrameShape(QFrame.Shape.NoFrame)
        scroll.setHorizontalScrollBarPolicy(
            Qt.ScrollBarPolicy.ScrollBarAsNeeded
        )
        scroll.setVerticalScrollBarPolicy(
            Qt.ScrollBarPolicy.ScrollBarAsNeeded
        )

        central = QWidget()
        self.setCentralWidget(scroll)
        scroll.setWidget(central)

        root = QVBoxLayout(central)
        root.setContentsMargins(24, 22, 24, 22)
        root.setSpacing(18)

        # HEADER

        header = QHBoxLayout()
        title_layout = QVBoxLayout()

        title = QLabel("AEGIS AI")
        title.setStyleSheet(
            "font-size:30px;font-weight:900;color:#38bdf8;"
        )

        subtitle = QLabel(
            "ADVANCED INTEGRATED COMPUTING & SECURITY PLATFORM"
            "  //  SECURITY OPERATIONS CENTER"
        )
        subtitle.setStyleSheet(
            "font-size:10px;color:#94a3b8;letter-spacing:2px;"
        )

        title_layout.addWidget(title)
        title_layout.addWidget(subtitle)

        header.addLayout(title_layout)
        header.addStretch()

        self.system_status = QLabel("● SYSTEM ONLINE")
        self.system_status.setStyleSheet(
            "color:#22c55e;font-weight:bold;font-size:13px;"
        )

        header.addWidget(self.system_status)
        root.addLayout(header)

        # EXISTING WINDOWS

        button_layout = QHBoxLayout()

        self.vision_button = QPushButton("VISION SECURITY")
        self.vision_button.clicked.connect(self.open_vision)

        self.history_button = QPushButton("SECURITY HISTORY")
        self.history_button.clicked.connect(self.open_history)

        self.architecture_button = QPushButton(
            "ARCHITECTURE MONITOR"
        )
        self.architecture_button.clicked.connect(
            self.open_architecture
        )

        self.soc_button = QPushButton("SOC TERMINAL")
        self.soc_button.clicked.connect(
            self.open_soc_terminal
        )

        for button in (
            self.vision_button,
            self.history_button,
            self.architecture_button,
            self.soc_button,
        ):
            button_layout.addWidget(button)

        root.addLayout(button_layout)

        # ADVANCED LABORATORIES

        lab_buttons = QHBoxLayout()

        self.digital_logic_button = QPushButton(
            "DIGITAL LOGIC LAB"
        )
        self.digital_logic_button.clicked.connect(
            self.open_digital_logic
        )

        self.ai_lab_button = QPushButton(
            "AI INTELLIGENCE LAB"
        )
        self.ai_lab_button.clicked.connect(
            self.open_ai_intelligence
        )

        self.gpu_lab_button = QPushButton(
            "CPU / GPU LAB"
        )
        self.gpu_lab_button.clicked.connect(
            lambda: self.open_laboratories("gpu_compute")
        )

        for button in (
            self.digital_logic_button,
            self.ai_lab_button,
            self.gpu_lab_button,
        ):
            lab_buttons.addWidget(button)

        root.addLayout(lab_buttons)

        # BENCHMARK & TESTING

        self.benchmark_button = QPushButton("BENCHMARK & TESTING")
        self.benchmark_button.clicked.connect(self.open_benchmark)

        benchmark_layout = QHBoxLayout()
        benchmark_layout.addWidget(self.benchmark_button)
        benchmark_layout.addStretch()
        root.addLayout(benchmark_layout)

        # SYSTEM SELF-TEST
        self.self_test_button = QPushButton("SYSTEM SELF-TEST")
        self.self_test_button.clicked.connect(self.open_system_self_test)
        self.self_test_button.setStyleSheet(
            "QPushButton {background:#14532d;color:white;"
            "font-weight:bold;padding:11px;border-radius:5px;}"
            "QPushButton:hover {background:#166534;}"
        )
        self_test_layout = QHBoxLayout()
        self_test_layout.addWidget(self.self_test_button)
        self_test_layout.addStretch()
        root.addLayout(self_test_layout)


        # =====================================================
        # UNIFIED INTELLIGENCE CENTER
        # =====================================================

        center_frame = QFrame()
        center_frame.setObjectName("panel")

        center_layout = QVBoxLayout(center_frame)
        center_layout.setContentsMargins(14, 12, 14, 12)
        center_layout.setSpacing(10)

        center_title = QLabel(
            "UNIFIED INTELLIGENCE CENTER"
        )
        center_title.setStyleSheet(
            "font-size:15px;font-weight:900;color:#38bdf8;"
        )
        center_layout.addWidget(center_title)

        center_subtitle = QLabel(
            "CENTRAL ACCESS // ALL AEGIS COMPUTING AND SECURITY LABS"
        )
        center_subtitle.setStyleSheet(
            "font-size:10px;color:#94a3b8;"
        )
        center_layout.addWidget(center_subtitle)

        module_grid = QGridLayout()
        module_grid.setSpacing(8)

        modules = [
            ("CPU ARCHITECTURE", "cpu"),
            ("MEMORY LAB", "memory"),
            ("DIGITAL LOGIC", "digital_logic"),
            ("PIPELINE", "pipeline"),
            ("SYSTEM BUS", "bus"),
            ("INTERRUPTS", "interrupts"),
            ("I/O CONTROLLER", "io"),
            ("GPU COMPUTE", "gpu_compute"),
            ("STACK LAB", "stack"),
            ("HEAP LAB", "heap"),
            ("RUNTIME", "runtime"),
            ("SECURITY LAB", "security"),
        ]

        for index, (label, module_name) in enumerate(modules):
            button = QPushButton(label)
            button.setMinimumHeight(42)
            button.clicked.connect(
                lambda checked=False, name=module_name:
                    self.open_laboratories(name)
            )
            module_grid.addWidget(
                button,
                index // 4,
                index % 4
            )

        center_layout.addLayout(module_grid)

        center_tools = QGridLayout()
        center_tools.setSpacing(8)

        tools = [
            ("VISION / OCR", self.open_vision),
            ("ARCHITECTURE CENTER", self.open_architecture),
            ("SOC TERMINAL", self.open_soc_terminal),
            ("SECURITY HISTORY", self.open_history),
            ("AI INTELLIGENCE", self.open_ai_intelligence),
            ("BENCHMARK", self.open_benchmark),
            ("SYSTEM SELF-TEST", self.open_system_self_test),
            ("DIGITAL LOGIC WINDOW", self.open_digital_logic),
            ("DESKTOP MODULE STATUS", self.open_desktop_status),
        ]

        for index, (label, callback) in enumerate(tools):
            button = QPushButton(label)
            button.setMinimumHeight(42)
            button.clicked.connect(callback)
            center_tools.addWidget(
                button,
                index // 4,
                index % 4
            )

        center_layout.addLayout(center_tools)

        root.addWidget(center_frame)

        # METRICS

        metrics = QGridLayout()
        metrics.setSpacing(10)

        self.packet_value = self.create_metric(
            metrics, 0, "ANALYZED PACKETS", "0", "#38bdf8"
        )

        self.threat_value = self.create_metric(
            metrics, 1, "DETECTED THREATS", "0", "#ef4444"
        )

        self.risk_value = self.create_metric(
            metrics, 2, "CURRENT RISK", "0%", "#f59e0b"
        )

        self.assembly_value = self.create_metric(
            metrics, 3, "ASSEMBLY EXECUTIONS", "0", "#a78bfa"
        )

        root.addLayout(metrics)


        # =====================================================
        # AEGIS UNIFIED SYSTEM MONITOR
        # =====================================================

        unified_frame = QFrame()
        unified_frame.setObjectName("panel")

        unified_layout = QVBoxLayout(unified_frame)

        unified_title = QLabel(
            "AEGIS UNIFIED SYSTEM MONITOR"
        )
        unified_title.setStyleSheet(
            "font-size:14px;font-weight:900;color:#38bdf8;"
        )
        unified_layout.addWidget(unified_title)

        unified_grid = QGridLayout()
        unified_grid.setSpacing(10)

        self.unified_health_label = QLabel("SYSTEM: CHECKING")
        self.unified_cpu_label = QLabel("CPU: --")
        self.unified_ram_label = QLabel("RAM: --")
        self.unified_assembly_label = QLabel("ASSEMBLY: CHECKING")

        self.unified_components_label = QLabel(
            "COMPONENTS: INITIALIZING"
        )
        self.unified_components_label.setWordWrap(True)

        for index, label in enumerate((
            self.unified_health_label,
            self.unified_cpu_label,
            self.unified_ram_label,
            self.unified_assembly_label,
        )):
            label.setMinimumHeight(35)
            label.setStyleSheet(
                "background:#0b1424;color:#38bdf8;"
                "font-weight:bold;padding:9px;"
                "border:1px solid #24364f;border-radius:5px;"
            )
            unified_grid.addWidget(label, 0, index)

        self.unified_components_label.setStyleSheet(
            "background:#0b1424;color:#cbd5e1;"
            "padding:10px;border:1px solid #24364f;"
            "border-radius:5px;font-size:11px;"
        )

        unified_layout.addLayout(unified_grid)
        unified_layout.addWidget(self.unified_components_label)

        root.addWidget(unified_frame)

        # =====================================================
        # SECURITY INTELLIGENCE CENTER
        # =====================================================

        security_frame = QFrame()
        security_frame.setObjectName("panel")
        security_layout = QVBoxLayout(security_frame)

        security_title = QLabel("AEGIS SECURITY INTELLIGENCE CENTER")
        security_title.setStyleSheet(
            "font-size:14px;font-weight:900;color:#a78bfa;"
        )
        security_layout.addWidget(security_title)

        self.security_ai_label = QLabel("PYTHON AI: WAITING FOR ANALYSIS")
        self.security_assembly_label = QLabel("NASM ASSEMBLY: WAITING")
        self.security_ocr_label = QLabel("OCR INTELLIGENCE: WAITING")
        self.security_explain_label = QLabel("EXPLAINABLE AI: WAITING")
        self.security_evidence_label = QLabel("EVIDENCE: NONE")
        self.security_register_label = QLabel("ASSEMBLY REGISTERS: N/A")

        for label in (
            self.security_ai_label,
            self.security_assembly_label,
            self.security_ocr_label,
            self.security_explain_label,
            self.security_evidence_label,
            self.security_register_label,
        ):
            label.setWordWrap(True)
            label.setMinimumHeight(30)
            label.setStyleSheet(
                "background:#0b1424;color:#cbd5e1;"
                "font-size:11px;padding:9px;"
                "border:1px solid #24364f;border-radius:5px;"
            )
            security_layout.addWidget(label)

        root.addWidget(security_frame)

        # LIVE SECURITY EVENT HISTORY
        event_frame = QFrame()
        event_frame.setObjectName("panel")
        event_layout = QVBoxLayout(event_frame)

        event_title = QLabel("LIVE SECURITY INTELLIGENCE HISTORY")
        event_title.setStyleSheet(
            "font-size:13px;font-weight:900;color:#38bdf8;"
        )
        event_layout.addWidget(event_title)

        self.security_event_history = QPlainTextEdit()
        self.security_event_history.setReadOnly(True)
        self.security_event_history.setMaximumBlockCount(10)
        self.security_event_history.setMinimumHeight(150)
        self.security_event_history.setPlaceholderText(
            "Waiting for OCR and network security events..."
        )
        event_layout.addWidget(self.security_event_history)

        root.addWidget(event_frame)

        self.refresh_unified_monitor()

        # LIVE NETWORK TELEMETRY

        network_frame = QFrame()
        network_frame.setObjectName("panel")

        network_layout = QVBoxLayout(network_frame)

        network_title = QLabel("LIVE NETWORK TELEMETRY")
        network_title.setStyleSheet(
            "font-size:13px;font-weight:bold;color:#38bdf8;"
        )
        network_layout.addWidget(network_title)

        telemetry = QHBoxLayout()

        self.capture_status = QLabel("CAPTURE: STOPPED")
        self.pps_label = QLabel("PACKETS/SEC: 0")
        self.bytes_label = QLabel("TOTAL BYTES: 0")
        self.tcp_label = QLabel("TCP: 0")
        self.udp_label = QLabel("UDP: 0")
        self.icmp_label = QLabel("ICMP: 0")
        self.other_label = QLabel("OTHER: 0")

        for label in (
            self.capture_status,
            self.pps_label,
            self.bytes_label,
            self.tcp_label,
            self.udp_label,
            self.icmp_label,
            self.other_label,
        ):
            label.setStyleSheet(
                "color:#cbd5e1;font-size:11px;font-weight:bold;"
            )
            telemetry.addWidget(label)

        network_layout.addLayout(telemetry)

        capture_buttons = QHBoxLayout()

        self.start_button = QPushButton("START LIVE CAPTURE")
        self.start_button.clicked.connect(self.start_capture)

        self.stop_button = QPushButton("STOP LIVE CAPTURE")
        self.stop_button.clicked.connect(self.stop_capture)
        self.stop_button.setEnabled(False)

        capture_buttons.addWidget(self.start_button)
        capture_buttons.addWidget(self.stop_button)
        capture_buttons.addStretch()

        network_layout.addLayout(capture_buttons)
        root.addWidget(network_frame)

        # CONTROLLED LAB SCENARIOS

        lab_frame = QFrame()
        lab_frame.setObjectName("panel")

        lab_layout = QHBoxLayout(lab_frame)

        lab_title = QLabel("CONTROLLED LAB SCENARIOS")
        lab_title.setStyleSheet(
            "font-weight:bold;color:#a78bfa;"
        )

        self.scenario_combo = QComboBox()
        self.scenario_combo.setMinimumWidth(260)

        scenarios = AegisLabScenarios.get_scenarios()

        if isinstance(scenarios, dict):
            for key, value in scenarios.items():
                label = (
                    value.get("name", key)
                    if isinstance(value, dict)
                    else key
                )
                self.scenario_combo.addItem(
                    str(label),
                    key
                )

        elif isinstance(scenarios, (list, tuple)):
            for scenario in scenarios:
                if isinstance(scenario, dict):
                    key = (
                        scenario.get("id")
                        or scenario.get("name")
                    )
                    label = scenario.get("name", key)

                    if key is not None:
                        self.scenario_combo.addItem(
                            str(label),
                            key
                        )
                else:
                    self.scenario_combo.addItem(
                        str(scenario),
                        scenario
                    )

        self.lab_button = QPushButton("RUN LAB ANALYSIS")
        self.lab_button.clicked.connect(
            self.run_lab_scenario
        )

        lab_layout.addWidget(lab_title)
        lab_layout.addWidget(self.scenario_combo)
        lab_layout.addWidget(self.lab_button)
        lab_layout.addStretch()

        root.addWidget(lab_frame)

        # NETWORK SECURITY TABLE

        table_title = QLabel("NETWORK SECURITY ANALYSIS")
        table_title.setStyleSheet(
            "font-size:14px;font-weight:bold;color:#38bdf8;"
        )
        root.addWidget(table_title)

        self.packet_table = QTableWidget()
        self.packet_table.setColumnCount(12)

        self.packet_table.setHorizontalHeaderLabels([
            "TIME",
            "SOURCE",
            "SOURCE IP",
            "DESTINATION IP",
            "PROTOCOL",
            "DEST PORT",
            "SIZE",
            "PACKET RATE",
            "FEATURE MASK",
            "ASSEMBLY RISK",
            "AI RESULT",
            "SEVERITY",
        ])

        self.packet_table.horizontalHeader().setSectionResizeMode(
            QHeaderView.ResizeMode.Stretch
        )

        self.packet_table.verticalHeader().setVisible(False)

        self.packet_table.setEditTriggers(
            QTableWidget.EditTrigger.NoEditTriggers
        )

        self.packet_table.setSelectionBehavior(
            QTableWidget.SelectionBehavior.SelectRows
        )

        self.packet_table.setAlternatingRowColors(True)
        self.packet_table.setSortingEnabled(False)

        root.addWidget(self.packet_table, 1)

        # SOC EVENT STREAM

        event_title = QLabel("SOC EVENT STREAM")
        event_title.setStyleSheet(
            "font-size:12px;font-weight:bold;color:#38bdf8;"
        )
        root.addWidget(event_title)

        # CENTRAL EVENT FILTERS
        filter_layout = QHBoxLayout()

        self.event_severity_filter = QComboBox()
        self.event_severity_filter.addItems([
            "ALL SEVERITIES", "CRITICAL", "WARNING", "NORMAL"
        ])

        self.event_module_filter = QComboBox()
        self.event_module_filter.addItem("ALL MODULES")

        self.event_clear_button = QPushButton("CLEAR VIEW")
        self.event_clear_button.clicked.connect(
            self.clear_central_events
        )

        filter_layout.addWidget(QLabel("SEVERITY:"))
        filter_layout.addWidget(self.event_severity_filter)
        filter_layout.addWidget(QLabel("MODULE:"))
        filter_layout.addWidget(self.event_module_filter)
        filter_layout.addWidget(self.event_clear_button)
        filter_layout.addStretch()
        root.addLayout(filter_layout)

        self.event_console = QPlainTextEdit()
        self.event_console.setReadOnly(True)
        self.event_console.setMaximumHeight(125)
        self.event_console.setPlaceholderText(
            "Network and laboratory analysis events appear here."
        )
        self.event_console.setStyleSheet(
            "background:#050b14;color:#cbd5e1;"
            "border:1px solid #24364f;border-radius:6px;"
            "font-family:Consolas;font-size:10px;padding:6px;"
        )
        root.addWidget(self.event_console)

        self.event_severity_filter.currentTextChanged.connect(
            self.filter_central_events
        )
        self.event_module_filter.currentTextChanged.connect(
            self.filter_central_events
        )

        # FOOTER

        footer = QLabel(
            "CISC x86-64 | REGISTERS | ALU | CONTROL UNIT | "
            "SYSTEM BUS | MEMORY | PIPELINE | AI | DIGITAL LOGIC"
        )
        footer.setStyleSheet(
            "color:#64748b;font-size:10px;padding:5px;"
        )
        root.addWidget(footer)

        self.apply_style()


    # =========================================================
    # UNIFIED SYSTEM MONITOR
    # =========================================================

    def refresh_unified_monitor(self):
        try:
            health = self.controller.health_check()

            if not isinstance(health, dict):
                health = {}

            healthy = bool(health.get("healthy", False))
            components = health.get("components", {})

            if not isinstance(components, dict):
                components = {}

            total = len(components)
            available = sum(
                1 for value in components.values()
                if value is True
            )

            self.unified_health_label.setText(
                "SYSTEM: HEALTHY"
                if healthy
                else "SYSTEM: ATTENTION"
            )

            self.unified_health_label.setStyleSheet(
                "background:#0b1424;color:"
                + ("#22c55e" if healthy else "#f59e0b")
                + ";font-weight:bold;padding:9px;"
                "border:1px solid #24364f;border-radius:5px;"
            )

            try:
                import psutil
                cpu_usage = psutil.cpu_percent(interval=None)
                ram_usage = psutil.virtual_memory().percent

                self.unified_cpu_label.setText(
                    f"CPU: {cpu_usage:.1f}%"
                )
                self.unified_ram_label.setText(
                    f"RAM: {ram_usage:.1f}%"
                )
            except Exception:
                self.unified_cpu_label.setText(
                    "CPU: SYSTEM METRICS UNAVAILABLE"
                )
                self.unified_ram_label.setText(
                    "RAM: SYSTEM METRICS UNAVAILABLE"
                )

            assembly_available = False

            try:
                from ai_engine.assembly_bridge import (
                    run_assembly_pipeline
                )
                assembly_result = run_assembly_pipeline(0, 0, 0, 0)
                assembly_available = bool(
                    assembly_result.get("available")
                )
            except Exception:
                assembly_available = False

            self.unified_assembly_label.setText(
                "NASM ASSEMBLY: ONLINE"
                if assembly_available
                else "NASM ASSEMBLY: UNAVAILABLE"
            )

            self.unified_assembly_label.setStyleSheet(
                "background:#0b1424;color:"
                + ("#22c55e" if assembly_available else "#f59e0b")
                + ";font-weight:bold;padding:9px;"
                "border:1px solid #24364f;border-radius:5px;"
            )

            # REAL COMPONENT AND LABORATORY HEALTH
            component_lines = [
                f"SYSTEM COMPONENTS: {available}/{total} ONLINE"
            ]

            for name, value in components.items():
                status = "ONLINE" if value is True else "CHECK"
                component_lines.append(
                    f"{name.upper()}: {status}"
                )

            lab_names = (
                "cpu",
                "memory",
                "digital_logic",
                "pipeline",
                "bus",
                "interrupts",
                "io",
                "gpu_compute",
                "stack",
                "heap",
                "runtime",
                "security",
            )

            lab_available = sum(
                1 for name in lab_names
                if components.get(name) is True
            )

            component_lines.insert(
                1,
                f"LABORATORIES ONLINE: {lab_available}/{len(lab_names)}"
            )

            component_lines.insert(
                2,
                "NASM ENGINE: " +
                ("ONLINE" if assembly_available else "UNAVAILABLE")
            )

            self.unified_components_label.setText(
                "\\n".join(component_lines)
            )

        except Exception as error:
            self.unified_health_label.setText(
                "SYSTEM MONITOR: ERROR"
            )
            self.unified_components_label.setText(
                f"Monitor error: {error}"
            )

    # =========================================================
    # METRICS
    # =========================================================

    def create_metric(
        self,
        layout,
        column,
        title,
        value,
        color
    ):
        frame = QFrame()
        frame.setObjectName("metric")

        box = QVBoxLayout(frame)

        title_label = QLabel(title)
        title_label.setStyleSheet(
            "color:#94a3b8;font-size:10px;font-weight:bold;"
        )

        value_label = QLabel(value)
        value_label.setStyleSheet(
            f"color:{color};font-size:27px;font-weight:900;"
        )

        box.addWidget(title_label)
        box.addWidget(value_label)

        layout.addWidget(frame, 0, column)

        return value_label

    # =========================================================
    # STYLE
    # =========================================================

    def apply_style(self):

        self.setStyleSheet("""
            QMainWindow, QWidget {
                background-color: #080e1b;
                color: #e2e8f0;
                font-family: Segoe UI;
            }

            QFrame#metric, QFrame#panel {
                background-color: #111c2e;
                border: 1px solid #24364f;
                border-radius: 8px;
            }

            QPushButton {
                background-color: #1d4ed8;
                color: white;
                border: none;
                border-radius: 5px;
                padding: 10px 14px;
                font-weight: bold;
            }

            QPushButton:hover {
                background-color: #2563eb;
            }

            QPushButton:disabled {
                background-color: #334155;
                color: #94a3b8;
            }

            QComboBox {
                background-color: #0f172a;
                color: #e2e8f0;
                border: 1px solid #334155;
                border-radius: 4px;
                padding: 7px;
            }

            QTableWidget {
                background-color: #0b1424;
                alternate-background-color: #111c2e;
                color: #e2e8f0;
                gridline-color: #263449;
                border: 1px solid #263449;
                selection-background-color: #1e40af;
            }

            QHeaderView::section {
                background-color: #17243a;
                color: #38bdf8;
                padding: 9px;
                border: none;
                font-weight: bold;
                font-size: 10px;
            }

            QStatusBar {
                background-color: #0f172a;
                color: #94a3b8;
            }
        """)

    # =========================================================
    # NETWORK CAPTURE
    # =========================================================

    def initialize_capture(self):

        callback = self.capture_bridge.packet_received.emit

        try:
            self.capture = AegisNetworkCapture(
                callback=callback
            )
        except TypeError:
            try:
                self.capture = AegisNetworkCapture(callback)
            except TypeError:
                self.capture = AegisNetworkCapture()

        self.log_event(
            "NETWORK",
            "NETWORK_CAPTURE_INITIALIZED",
            {"available": self.capture is not None}
        )

    def start_capture(self):

        if self.capture_running:
            return

        try:
            try:
                self.capture.start()
            except TypeError:
                self.capture.start(
                    self.capture_bridge.packet_received.emit
                )

            self.capture_running = True

            self.capture_status.setText("CAPTURE: RUNNING")
            self.capture_status.setStyleSheet(
                "color:#22c55e;font-weight:bold;"
            )

            self.start_button.setEnabled(False)
            self.stop_button.setEnabled(True)

            self.system_status.setText("● LIVE MONITORING")
            self.system_status.setStyleSheet(
                "color:#22c55e;font-weight:bold;"
            )

            self.statusBar().showMessage(
                "Live network traffic is being monitored."
            )

            self.log_event(
                "NETWORK",
                "LIVE_CAPTURE_STARTED"
            )

        except Exception as error:
            self.log_event(
                "NETWORK",
                "LIVE_CAPTURE_START_FAILED",
                {"error": str(error)},
                "WARNING"
            )

            QMessageBox.critical(
                self,
                "Network Capture Error",
                str(error)
            )

    def stop_capture(self):

        if not self.capture_running:
            return

        try:
            self.capture.stop()

            self.log_event(
                "NETWORK",
                "LIVE_CAPTURE_STOPPED"
            )

        except Exception as error:
            self.log_event(
                "NETWORK",
                "LIVE_CAPTURE_STOP_FAILED",
                {"error": str(error)},
                "WARNING"
            )

            self.statusBar().showMessage(
                f"Capture stop error: {error}"
            )

        self.capture_running = False

        self.capture_status.setText("CAPTURE: STOPPED")
        self.capture_status.setStyleSheet(
            "color:#f59e0b;font-weight:bold;"
        )

        self.start_button.setEnabled(True)
        self.stop_button.setEnabled(False)

        self.system_status.setText("● SYSTEM ONLINE")
        self.system_status.setStyleSheet(
            "color:#22c55e;font-weight:bold;"
        )

    def process_live_packet(self, captured_packet):

        try:
            result = self.controller.analyze_captured_packet(
                captured_packet
            )

            self.display_analysis_result(
                result,
                "LIVE"
            )

        except Exception as error:
            self.log_event(
                "NETWORK",
                "LIVE_PACKET_ANALYSIS_FAILED",
                {"error": str(error)},
                "WARNING"
            )

            self.statusBar().showMessage(
                f"Network analysis error: {error}"
            )

    def update_capture_statistics(self):

        if self.capture is None:
            return

        try:
            stats = self.capture.get_statistics()

            self.pps_label.setText(
                f"PACKETS/SEC: {stats.get('packets_per_second', 0)}"
            )

            self.bytes_label.setText(
                f"TOTAL BYTES: {stats.get('total_bytes', 0):,}"
            )

            protocols = stats.get(
                "protocol_counts",
                {}
            )

            self.tcp_label.setText(
                f"TCP: {protocols.get('TCP', 0)}"
            )
            self.udp_label.setText(
                f"UDP: {protocols.get('UDP', 0)}"
            )
            self.icmp_label.setText(
                f"ICMP: {protocols.get('ICMP', 0)}"
            )
            self.other_label.setText(
                f"OTHER: {protocols.get('OTHER', 0)}"
            )

            if stats.get("error"):
                self.statusBar().showMessage(
                    str(stats["error"])
                )

        except Exception as error:
            self.statusBar().showMessage(
                f"Statistics error: {error}"
            )

    def show_capture_error(self, message):

        self.log_event(
            "NETWORK",
            "NETWORK_CAPTURE_ERROR",
            {"message": message},
            "WARNING"
        )

        QMessageBox.warning(
            self,
            "Network Capture",
            message
        )

    # =========================================================
    # LAB SCENARIOS
    # =========================================================

    def run_lab_scenario(self):

        scenario_key = self.scenario_combo.currentData()

        if scenario_key is None:
            scenario_key = self.scenario_combo.currentText()

        self.log_event(
            "LAB_SCENARIO",
            "LAB_SCENARIO_STARTED",
            {"scenario": str(scenario_key)}
        )

        try:
            packet = AegisLabScenarios.get_scenario(
                scenario_key
            )

            if not packet:
                self.log_event(
                    "LAB_SCENARIO",
                    "LAB_SCENARIO_NOT_FOUND",
                    {"scenario": str(scenario_key)},
                    "WARNING"
                )

                QMessageBox.warning(
                    self,
                    "LAB Scenario",
                    "Scenario not found."
                )
                return

            packet = dict(packet)
            packet["analysis_source"] = "LAB"

            if "source_ip" not in packet:
                packet["source_ip"] = packet.get(
                    "src_ip",
                    "192.168.1.10"
                )

            if "destination_ip" not in packet:
                packet["destination_ip"] = packet.get(
                    "dst_ip",
                    "192.168.1.20"
                )

            if "destination_port" not in packet:
                packet["destination_port"] = packet.get(
                    "dst_port",
                    0
                )

            result = self.controller.security_analyze_packet(packet)

            self.display_analysis_result(
                result,
                "LAB"
            )

            self.log_event(
                "LAB_SCENARIO",
                "LAB_SCENARIO_COMPLETED",
                {
                    "scenario": str(scenario_key),
                    "result": result
                }
            )

            self.statusBar().showMessage(
                f"LAB scenario completed: {scenario_key}"
            )

        except Exception as error:
            self.log_event(
                "LAB_SCENARIO",
                "LAB_SCENARIO_FAILED",
                {
                    "scenario": str(scenario_key),
                    "error": str(error)
                },
                "WARNING"
            )

            QMessageBox.critical(
                self,
                "LAB Analysis Error",
                str(error)
            )

    # =========================================================
    # DIGITAL LOGIC LAB
    # =========================================================

    def open_desktop_status(self):
        if self.desktop_status_window is None:
            self.desktop_status_window = DesktopStatusPanel(
                registry=self.desktop_module_registry
            )

        self.desktop_status_window.refresh()
        self.desktop_status_window.show()
        self.desktop_status_window.raise_()
        self.desktop_status_window.activateWindow()

    def open_digital_logic(self):

        try:
            if self.digital_logic_window is None:
                self.digital_logic_window = DigitalLogicWindow(
                    self
                )

            self.digital_logic_window.show()
            self.digital_logic_window.raise_()
            self.digital_logic_window.activateWindow()

            self.log_event(
                "DIGITAL_LOGIC",
                "DIGITAL_LOGIC_WINDOW_OPENED"
            )

        except Exception as error:
            self.log_event(
                "DIGITAL_LOGIC",
                "DIGITAL_LOGIC_WINDOW_OPEN_FAILED",
                {"error": str(error)},
                "WARNING"
            )

            QMessageBox.critical(
                self,
                "Digital Logic Lab",
                str(error)
            )

    # =========================================================
    # AI INTELLIGENCE LAB
    # =========================================================

    def open_ai_intelligence(self):

        try:
            if self.ai_intelligence_window is None:
                self.ai_intelligence_window = AIIntelligenceWindow(
                    self,
                    logger=self.logger
                )

            self.ai_intelligence_window.show()
            self.ai_intelligence_window.raise_()
            self.ai_intelligence_window.activateWindow()

            self.log_event(
                "AI_INTELLIGENCE",
                "AI_INTELLIGENCE_WINDOW_OPENED"
            )

        except Exception as error:
            self.log_event(
                "AI_INTELLIGENCE",
                "AI_INTELLIGENCE_WINDOW_OPEN_FAILED",
                {"error": str(error)},
                "WARNING"
            )

            QMessageBox.critical(
                self,
                "AI Intelligence Laboratory",
                str(error)
            )

    # =========================================================
    # OTHER LABORATORIES
    # =========================================================

    def open_laboratories(self, selected_module=None):

        if self.laboratory_window is None:

            self.laboratory_window = QDialog(self)
            self.laboratory_window.setWindowTitle(
                "AEGIS AI | Advanced Laboratories"
            )
            self.laboratory_window.resize(900, 650)

            layout = QVBoxLayout(
                self.laboratory_window
            )

            title = QLabel(
                "AEGIS ADVANCED COMPUTING LABORATORIES"
            )
            title.setStyleSheet(
                "font-size:19px;font-weight:900;color:#38bdf8;"
            )
            layout.addWidget(title)

            description = QLabel(
                "AI INTELLIGENCE | CPU-GPU COMPUTING"
            )
            description.setStyleSheet(
                "color:#94a3b8;font-size:11px;"
            )
            layout.addWidget(description)

            buttons = QHBoxLayout()

            modules = [
                ("CPU / GPU", "gpu_compute"),
            ]

            for label, module_name in modules:

                button = QPushButton(label)
                button.clicked.connect(
                    lambda checked=False, name=module_name:
                    self.run_laboratory(name)
                )
                buttons.addWidget(button)

            layout.addLayout(buttons)

            self.lab_output = QPlainTextEdit()
            self.lab_output.setReadOnly(True)
            self.lab_output.setPlaceholderText(
                "Laboratory results will appear here."
            )
            self.lab_output.setStyleSheet(
                "background:#050b14;"
                "color:#cbd5e1;"
                "font-family:Consolas;"
                "font-size:11px;"
                "border:1px solid #24364f;"
            )

            layout.addWidget(self.lab_output)

            close_button = QPushButton("CLOSE")
            close_button.clicked.connect(
                self.laboratory_window.hide
            )
            layout.addWidget(close_button)

        self.laboratory_window.show()
        self.laboratory_window.raise_()
        self.laboratory_window.activateWindow()

        self.log_event(
            "COMPUTING_LAB",
            "COMPUTING_LAB_WINDOW_OPENED",
            {"selected_module": selected_module}
        )

        if selected_module:
            self.run_laboratory(selected_module)

    def run_laboratory(self, module_name):

        self.lab_output.setPlainText(
            f"Running {module_name} laboratory..."
        )

        self.log_event(
            "COMPUTING_LAB",
            "LABORATORY_EXECUTION_STARTED",
            {"module": module_name}
        )

        QApplication.processEvents()

        try:
            result = self.controller.run_module(
                module_name
            )

            output = json.dumps(
                result,
                indent=4,
                ensure_ascii=False,
                default=str
            )

            self.lab_output.setPlainText(output)

            self.append_central_event(
                f"[{datetime.now().strftime('%H:%M:%S')}] "
                f"[LAB] {module_name} completed"
            )

            self.log_event(
                "COMPUTING_LAB",
                "LABORATORY_EXECUTION_COMPLETED",
                {
                    "module": module_name,
                    "result": result
                }
            )

            self.statusBar().showMessage(
                f"{module_name} laboratory completed."
            )

        except Exception as error:

            self.lab_output.setPlainText(
                f"LABORATORY ERROR\n\n{error}"
            )

            self.log_event(
                "COMPUTING_LAB",
                "LABORATORY_EXECUTION_FAILED",
                {
                    "module": module_name,
                    "error": str(error)
                },
                "WARNING"
            )

            QMessageBox.critical(
                self,
                "AEGIS Laboratory Error",
                str(error)
            )

    # =========================================================
    # ANALYSIS DISPLAY
    # =========================================================

    def display_analysis_result(
        self,
        result,
        source="LIVE"
    ):

        if not isinstance(result, dict):
            result = {
                "raw_result": result
            }

        self.update_security_intelligence(result, source)

        packet = result.get(
            "packet",
            result
        )

        assembly = result.get(
            "assembly",
            {}
        )

        ai = result.get(
            "ai",
            {}
        )

        if not isinstance(packet, dict):
            packet = {}

        if not isinstance(assembly, dict):
            assembly = {}

        if not isinstance(ai, dict):
            ai = {}

        self.total_packets += 1

        decision = str(
            result.get("decision_name")
            or result.get("decision")
            or assembly.get("decision", "UNKNOWN")
        ).upper()

        is_threat = result.get(
            "is_threat",
            decision in (
                "WARNING",
                "CRITICAL",
                "2",
                "1"
            )
        )

        risk = result.get(
            "combined_risk",
            result.get("risk_score", 0)
        )

        try:
            risk = int(float(risk))
        except (ValueError, TypeError):
            risk = 0

        if bool(is_threat):
            self.detected_threats += 1

        self.current_risk = max(
            0,
            min(100, risk)
        )

        assembly_was_executed = (
            assembly.get("available") is True
        )

        if assembly_was_executed:
            self.assembly_executions += 1

        self.packet_value.setText(
            str(self.total_packets)
        )

        self.threat_value.setText(
            str(self.detected_threats)
        )

        self.risk_value.setText(
            f"{self.current_risk}%"
        )

        self.assembly_value.setText(
            str(self.assembly_executions)
        )

        timestamp = packet.get(
            "timestamp",
            datetime.now().strftime("%H:%M:%S")
        )

        if isinstance(timestamp, datetime):
            timestamp = timestamp.strftime(
                "%H:%M:%S"
            )

        source_ip = packet.get(
            "source_ip",
            packet.get("src_ip", "UNKNOWN")
        )

        destination_ip = packet.get(
            "destination_ip",
            packet.get("dst_ip", "UNKNOWN")
        )

        protocol = packet.get(
            "protocol",
            "UNKNOWN"
        )

        destination_port = packet.get(
            "destination_port",
            packet.get("dst_port", 0)
        )

        packet_size = packet.get(
            "packet_size",
            0
        )

        packet_rate = packet.get(
            "packet_rate",
            0
        )

        feature_mask = assembly.get(
            "feature_mask",
            0
        )

        if assembly_was_executed:
            try:
                feature_mask_text = (
                    f"{int(feature_mask):04b}"
                )
            except (ValueError, TypeError):
                feature_mask_text = str(
                    feature_mask
                )
        else:
            feature_mask_text = "N/A"

        assembly_risk = (
            assembly.get(
                "risk_score",
                assembly.get("risk", "N/A")
            )
            if assembly_was_executed
            else "N/A"
        )

        ai_status = ai.get(
            "status",
            "UNKNOWN"
        )

        row = self.packet_table.rowCount()
        self.packet_table.insertRow(row)

        values = [
            str(timestamp),
            source,
            str(source_ip),
            str(destination_ip),
            str(protocol),
            str(destination_port),
            str(packet_size),
            str(packet_rate),
            feature_mask_text,
            str(assembly_risk),
            str(ai_status),
            decision,
        ]

        for column, value in enumerate(values):

            item = QTableWidgetItem(value)

            item.setTextAlignment(
                Qt.AlignmentFlag.AlignCenter
            )

            if column == 1:
                item.setForeground(
                    QColor(
                        "#38bdf8"
                        if source == "LIVE"
                        else "#a78bfa"
                    )
                )

            if column == 11:
                if "CRITICAL" in decision:
                    item.setForeground(
                        QColor("#ef4444")
                    )
                elif "WARNING" in decision:
                    item.setForeground(
                        QColor("#f59e0b")
                    )
                else:
                    item.setForeground(
                        QColor("#22c55e")
                    )

            self.packet_table.setItem(
                row,
                column,
                item
            )

        self.packet_table.scrollToBottom()

        while self.packet_table.rowCount() > 500:
            self.packet_table.removeRow(0)

        self.log_soc_event(
            timestamp=timestamp,
            source=source,
            source_ip=source_ip,
            destination_ip=destination_ip,
            protocol=protocol,
            decision=decision,
            risk=self.current_risk,
            assembly_ok=assembly_was_executed,
            ai_status=ai_status,
        )

        # Central security log.
        # Each analyzed packet is logged once here.

        self.log_event(
            "NETWORK_ANALYSIS",
            "PACKET_ANALYSIS_COMPLETED",
            {
                "timestamp": str(timestamp),
                "source": source,
                "source_ip": str(source_ip),
                "destination_ip": str(destination_ip),
                "protocol": str(protocol),
                "destination_port": destination_port,
                "packet_size": packet_size,
                "decision": decision,
                "risk": self.current_risk,
                "assembly_executed": assembly_was_executed,
                "ai_status": ai_status
            },
            (
                "CRITICAL"
                if "CRITICAL" in decision
                else (
                    "WARNING"
                    if "WARNING" in decision
                    else "NORMAL"
                )
            )
        )

        if self.soc_terminal is not None:
            if self.soc_terminal.isVisible():
                self.soc_terminal.process_event(
                    result,
                    source
                )

    # =========================================================
    # SOC EVENT STREAM
    # =========================================================

    def log_soc_event(
        self,
        timestamp,
        source,
        source_ip,
        destination_ip,
        protocol,
        decision,
        risk,
        assembly_ok,
        ai_status,
    ):

        assembly_label = (
            "EXECUTED"
            if assembly_ok
            else "UNAVAILABLE"
        )

        line = (
            f"[{timestamp}] [{source}] {protocol} "
            f"{source_ip} -> {destination_ip} | "
            f"ASM:{assembly_label} | AI:{ai_status} | "
            f"RISK:{risk}% | DECISION:{decision}"
        )

        self.append_central_event(line)

        document = self.event_console.document()

        while document.blockCount() > 250:
            cursor = self.event_console.textCursor()

            cursor.movePosition(
                cursor.MoveOperation.Start
            )

            cursor.select(
                cursor.SelectionType.BlockUnderCursor
            )

            cursor.removeSelectedText()
            cursor.deleteChar()

        scrollbar = (
            self.event_console.verticalScrollBar()
        )

        scrollbar.setValue(
            scrollbar.maximum()
        )

    # =========================================================
    # VISION WINDOW
    # =========================================================

    def open_vision(self):

        try:
            if self.vision_window is None:
                self.vision_window = VisionWindow(
                    controller=self.visual_controller
                )

                self.vision_window.ocr_event.connect(
                    self.handle_ocr_event
                )

            self.vision_window.show()
            self.vision_window.raise_()
            self.vision_window.activateWindow()

            self.log_event(
                "VISION",
                "VISION_WINDOW_OPENED"
            )

        except Exception as error:
            self.log_event(
                "VISION",
                "VISION_WINDOW_OPEN_FAILED",
                {"error": str(error)},
                "WARNING"
            )

            QMessageBox.critical(
                self,
                "Vision Security",
                str(error)
            )

    def update_security_intelligence(self, result, source="LIVE"):

        if not isinstance(result, dict):
            return

        def as_dict(value):
            return value if isinstance(value, dict) else {}

        threat = as_dict(result.get("threat_analysis"))
        if not threat:
            threat = as_dict(result.get("ocr_threat_analysis"))

        assembly = as_dict(result.get("assembly"))
        explain = as_dict(result.get("explainability"))
        ai = as_dict(result.get("ai"))

        risk = threat.get(
            "risk_score",
            result.get("risk_score", result.get("combined_risk", "N/A"))
        )
        level = (
            threat.get("risk_level")
            or result.get("risk_level")
            or ai.get("risk_level")
            or result.get("severity")
            or result.get("decision_name")
            or "UNKNOWN"
        )

        self.security_ai_label.setText(
            f"PYTHON AI: Risk {risk}/100 | Level: {str(level).upper()}"
        )

        if assembly.get("executed") or assembly.get("available"):
            decision = assembly.get(
                "decision_name",
                assembly.get("decision", "UNKNOWN")
            )
            mask = assembly.get("feature_mask", "N/A")
            registers = as_dict(
                assembly.get("registers")
                or assembly.get("input_registers")
                or assembly.get("register_snapshot")
            )
            register_text = ", ".join(
                f"{key}={value}" for key, value in list(registers.items())[:8]
            ) if registers else "Register snapshot unavailable"

            self.security_assembly_label.setText(
                f"NASM ASSEMBLY: {decision} | Feature mask: {mask}"
            )
            self.security_register_label.setText(
                f"ASSEMBLY REGISTERS: {register_text}"
            )
        else:
            self.security_assembly_label.setText(
                "NASM ASSEMBLY: No execution result in this event"
            )
            self.security_register_label.setText(
                "ASSEMBLY REGISTERS: N/A"
            )

        extracted = (
            result.get("extracted_text")
            or result.get("text")
            or threat.get("extracted_text")
            or ""
        )
        if isinstance(extracted, (dict, list)):
            extracted = str(extracted)
        extracted = " ".join(str(extracted).split())

        findings = (
            threat.get("findings")
            or result.get("findings")
            or threat.get("matched_categories")
            or []
        )
        if isinstance(findings, dict):
            findings = list(findings.keys())
        if not isinstance(findings, (list, tuple)):
            findings = [findings]

        findings_text = ", ".join(str(item) for item in findings[:8]) or "No findings"

        self.security_ocr_label.setText(
            f"OCR INTELLIGENCE [{source}]: "
            f"{extracted[:350] if extracted else 'No OCR text in this event'}"
        )
        self.security_evidence_label.setText(
            f"EVIDENCE / THREAT FINDINGS: {findings_text[:500]}"
        )

        summary = (
            explain.get("summary")
            or explain.get("decision_reason")
            or explain.get("explanation")
            or "No explainability report in this event"
        )
        actions = explain.get("recommended_actions", [])
        if isinstance(actions, str):
            actions_text = actions
        elif isinstance(actions, (list, tuple)):
            actions_text = "; ".join(str(item) for item in actions[:4])
        else:
            actions_text = ""

        explanation_text = f"EXPLAINABLE AI: {summary}"
        if actions_text:
            explanation_text += f" | ACTIONS: {actions_text}"

        self.security_explain_label.setText(
            explanation_text[:1200]
        )

        timestamp = datetime.now().strftime("%H:%M:%S")
        event_line = (
            f"[{timestamp}] [{source}] "
            f"RISK={risk} LEVEL={str(level).upper()} "
            f"ASSEMBLY={assembly.get('decision_name', assembly.get('decision', 'N/A'))}"
        )

        if hasattr(self, "security_event_history"):
            self.security_event_history.appendPlainText(event_line)

        if hasattr(self, "event_console"):
            self.append_central_event(
                f"[{timestamp}] [SECURITY INTELLIGENCE] {event_line}"
            )

    def handle_ocr_event(self, result):

        try:
            if not isinstance(result, dict):
                return

            self.update_security_intelligence(result, "OCR")

            if self.soc_terminal is None:
                self.soc_terminal = SOCTerminal(self)

            self.soc_terminal.process_ocr_event(
                result
            )

            timestamp = datetime.now().strftime(
                "%H:%M:%S"
            )

            risk_score = result.get(
                "risk_score",
                result.get("score", 0)
            )

            risk_level = result.get(
                "risk_level",
                result.get("level", "UNKNOWN")
            )

            self.append_central_event(
                f"[{timestamp}] [OCR] "
                f"Risk: {risk_score} | "
                f"Level: {risk_level}"
            )

            self.log_event(
                "VISION",
                "OCR_EVENT_TRANSFERRED_TO_SOC",
                {
                    "risk_score": risk_score,
                    "risk_level": risk_level
                },
                (
                    "WARNING"
                    if str(risk_level).upper()
                    in ("HIGH", "CRITICAL", "DANGEROUS")
                    else "NORMAL"
                )
            )

            self.statusBar().showMessage(
                f"OCR analysis transferred to SOC | "
                f"Risk: {risk_level}"
            )

        except Exception as error:
            self.log_event(
                "VISION",
                "OCR_SOC_TRANSFER_FAILED",
                {"error": str(error)},
                "WARNING"
            )

            self.statusBar().showMessage(
                f"OCR -> SOC transfer error: {error}"
            )

            print(
                f"[OCR -> SOC ERROR] {error}",
                flush=True
            )

    # =========================================================
    # ARCHITECTURE WINDOW
    # =========================================================

    def open_architecture(self):

        try:
            if self.architecture_window is None:
                self.architecture_window = ArchitectureWindow(
                    monitor=self.monitor
                )

            self.architecture_window.show()
            self.architecture_window.raise_()
            self.architecture_window.activateWindow()

            self.log_event(
                "ARCHITECTURE",
                "ARCHITECTURE_WINDOW_OPENED"
            )

        except Exception as error:
            self.log_event(
                "ARCHITECTURE",
                "ARCHITECTURE_WINDOW_OPEN_FAILED",
                {"error": str(error)},
                "WARNING"
            )

            QMessageBox.critical(
                self,
                "Architecture Monitor",
                str(error)
            )

    # =========================================================
    # SOC TERMINAL
    # =========================================================

    def open_soc_terminal(self):

        try:
            if self.soc_terminal is None:
                self.soc_terminal = SOCTerminal(self)

            self.soc_terminal.show()
            self.soc_terminal.raise_()
            self.soc_terminal.activateWindow()

            self.log_event(
                "SOC",
                "SOC_TERMINAL_OPENED"
            )

        except Exception as error:
            self.log_event(
                "SOC",
                "SOC_TERMINAL_OPEN_FAILED",
                {"error": str(error)},
                "WARNING"
            )

            QMessageBox.critical(
                self,
                "SOC Terminal",
                str(error)
            )

    # =========================================================
    # SECURITY HISTORY
    # =========================================================

    def open_history(self):

        try:
            history = SecurityHistory()

            if self.history_window is not None:
                self.history_window.close()

            dialog = QDialog(self)

            dialog.setWindowTitle(
                "AEGIS AI | Security Event History"
            )
            dialog.resize(1250, 760)

            dialog.setStyleSheet("""
                QDialog {
                    background-color: #07111f;
                    color: #e2e8f0;
                }
                QLabel {
                    color: #e2e8f0;
                }
                QComboBox, QLineEdit {
                    background-color: #0d1b2c;
                    color: #e2e8f0;
                    border: 1px solid #263b52;
                    padding: 7px;
                    border-radius: 5px;
                }
                QPushButton {
                    background-color: #123047;
                    color: #e2e8f0;
                    border: 1px solid #28516b;
                    padding: 8px 14px;
                    border-radius: 5px;
                }
                QPushButton:hover {
                    background-color: #164767;
                }
                QTableWidget, QPlainTextEdit {
                    background-color: #0a1726;
                    color: #dbeafe;
                    border: 1px solid #263b52;
                    gridline-color: #263b52;
                }
                QHeaderView::section {
                    background-color: #10243a;
                    color: #38bdf8;
                    padding: 7px;
                    border: 0;
                }
            """)

            layout = QVBoxLayout(dialog)

            title = QLabel(
                "AEGIS | SECURITY EVENT HISTORY"
            )
            title.setStyleSheet(
                "font-size:20px;font-weight:bold;color:#38bdf8;"
            )
            layout.addWidget(title)

            session_info = QLabel()
            layout.addWidget(session_info)

            filter_layout = QHBoxLayout()

            session_filter = QComboBox()
            session_filter.addItems([
                "CURRENT SESSION",
                "PREVIOUS SESSIONS",
                "ALL SESSIONS"
            ])

            source_filter = QComboBox()
            source_filter.addItems([
                "ALL SOURCES",
                "VISION",
                "LAB",
                "CPU",
                "NETWORK",
                "CENTRAL_SECURITY_LOG",
                "VISION_HISTORY"
            ])

            search_input = QLineEdit()
            search_input.setPlaceholderText(
                "Search event, source, severity..."
            )

            filter_layout.addWidget(session_filter)
            filter_layout.addWidget(source_filter)
            filter_layout.addWidget(search_input)

            layout.addLayout(filter_layout)

            summary = QLabel()
            summary.setStyleSheet(
                "font-size:13px;color:#7dd3fc;padding:5px;"
            )
            layout.addWidget(summary)

            table = QTableWidget()
            table.setColumnCount(5)

            table.setHorizontalHeaderLabels([
                "TIMESTAMP",
                "EVENT",
                "SEVERITY",
                "SOURCE",
                "RISK / DECISION"
            ])

            table.setSelectionBehavior(
                QTableWidget.SelectionBehavior.SelectRows
            )

            table.setSelectionMode(
                QTableWidget.SelectionMode.SingleSelection
            )

            table.setEditTriggers(
                QTableWidget.EditTrigger.NoEditTriggers
            )

            table.horizontalHeader().setSectionResizeMode(
                QHeaderView.ResizeMode.Stretch
            )

            layout.addWidget(table, 3)

            detail_title = QLabel("EVENT DETAILS")
            detail_title.setStyleSheet(
                "font-weight:bold;color:#38bdf8;"
            )
            layout.addWidget(detail_title)

            detail = QPlainTextEdit()
            detail.setReadOnly(True)
            detail.setPlaceholderText(
                "Select an event to inspect its full details."
            )
            layout.addWidget(detail, 2)

            all_records = history.get_all()
            visible_records = []

            def get_source(record):
                return str(
                    record.get("source")
                    or record.get("record_source")
                    or "UNKNOWN"
                ).upper()

            def get_risk_decision(record):
                details = record.get(
                    "details",
                    {}
                )

                if isinstance(details, dict):
                    risk = details.get(
                        "combined_risk",
                        details.get(
                            "risk_score",
                            record.get("risk_score")
                        )
                    )

                    decision = details.get(
                        "decision",
                        record.get("python_decision", "")
                    )

                else:
                    risk = record.get("risk_score")
                    decision = record.get(
                        "python_decision",
                        ""
                    )

                if risk is not None:
                    return f"{risk} | {decision}"

                return str(decision or "-")

            def refresh_table():

                nonlocal visible_records

                selected_session = (
                    session_filter.currentText()
                )

                selected_source = (
                    source_filter.currentText()
                )

                search_text = (
                    search_input.text().strip().lower()
                )

                if selected_session == "CURRENT SESSION":
                    records = history.get_current_session()

                elif selected_session == "PREVIOUS SESSIONS":
                    records = history.get_previous_sessions()

                else:
                    records = history.get_all()

                filtered = []

                for record in records:

                    source = get_source(record)

                    if selected_source != "ALL SOURCES":
                        if selected_source not in source:
                            continue

                    if search_text:
                        searchable = json.dumps(
                            record,
                            ensure_ascii=False,
                            default=str
                        ).lower()

                        if search_text not in searchable:
                            continue

                    filtered.append(record)

                visible_records = filtered

                table.setRowCount(
                    len(filtered)
                )

                for row, record in enumerate(filtered):

                    values = [
                        str(record.get("timestamp", "-")),
                        str(record.get("event_type", "UNKNOWN")),
                        str(record.get("severity", "UNKNOWN")),
                        get_source(record),
                        get_risk_decision(record)
                    ]

                    for column, value in enumerate(values):
                        table.setItem(
                            row,
                            column,
                            QTableWidgetItem(value)
                        )

                    severity_item = table.item(
                        row,
                        2
                    )

                    severity = values[2].upper()

                    if severity in ("CRITICAL", "HIGH"):
                        severity_item.setForeground(
                            QColor("#fb7185")
                        )

                    elif severity in ("WARNING", "MEDIUM"):
                        severity_item.setForeground(
                            QColor("#fbbf24")
                        )

                    else:
                        severity_item.setForeground(
                            QColor("#4ade80")
                        )

                summary.setText(
                    f"DISPLAYED: {len(filtered)} | "
                    f"TOTAL STORED: {len(all_records)}"
                )

                session_info.setText(
                    "SESSION STARTED: "
                    + history.session_started_at.strftime(
                        "%Y-%m-%d %H:%M:%S"
                    )
                )

                detail.clear()

            def show_selected_event():

                row = table.currentRow()

                if row < 0 or row >= len(visible_records):
                    detail.clear()
                    return

                record = visible_records[row]

                detail.setPlainText(
                    json.dumps(
                        record,
                        indent=4,
                        ensure_ascii=False,
                        default=str
                    )
                )

            session_filter.currentIndexChanged.connect(
                refresh_table
            )

            source_filter.currentIndexChanged.connect(
                refresh_table
            )

            search_input.textChanged.connect(
                refresh_table
            )

            table.itemSelectionChanged.connect(
                show_selected_event
            )

            button_layout = QHBoxLayout()

            refresh_button = QPushButton("REFRESH")

            def refresh_history():
                history.load()
                refresh_table()

                self.log_event(
                    "SECURITY_HISTORY",
                    "SECURITY_HISTORY_REFRESHED"
                )

            refresh_button.clicked.connect(
                refresh_history
            )

            close_button = QPushButton("CLOSE")
            close_button.clicked.connect(
                dialog.accept
            )

            button_layout.addWidget(refresh_button)
            button_layout.addStretch()
            button_layout.addWidget(close_button)

            layout.addLayout(button_layout)

            self.history_window = dialog

            refresh_table()

            self.log_event(
                "SECURITY_HISTORY",
                "SECURITY_HISTORY_WINDOW_OPENED"
            )

            dialog.exec()

        except Exception as error:
            self.log_event(
                "SECURITY_HISTORY",
                "SECURITY_HISTORY_OPEN_FAILED",
                {"error": str(error)},
                "WARNING"
            )

            QMessageBox.warning(
                self,
                "Security History",
                str(error)
            )

    def open_system_self_test(self):
        try:
            if self.system_self_test_window is None:
                self.system_self_test_window = SystemSelfTestWindow(
                    self,
                    logger=self.logger
                )

            self.system_self_test_window.show()
            self.system_self_test_window.raise_()
            self.system_self_test_window.activateWindow()

            self.log_event(
                "SYSTEM_SELF_TEST",
                "SYSTEM_SELF_TEST_WINDOW_OPENED"
            )

        except Exception as error:
            self.log_event(
                "SYSTEM_SELF_TEST",
                "SYSTEM_SELF_TEST_WINDOW_OPEN_FAILED",
                {"error": str(error)},
                "WARNING"
            )
            QMessageBox.warning(
                self,
                "System Self-Test",
                str(error)
            )

    def open_benchmark(self):
        try:
            if self.benchmark_window is None:
                self.benchmark_window = BenchmarkWindow(
                    self,
                    logger=self.logger
                )

            self.benchmark_window.show()
            self.benchmark_window.raise_()
            self.benchmark_window.activateWindow()

            self.log_event(
                "BENCHMARK",
                "BENCHMARK_WINDOW_OPENED"
            )

        except Exception as error:
            self.log_event(
                "BENCHMARK",
                "BENCHMARK_WINDOW_OPEN_FAILED",
                {"error": str(error)},
                "WARNING"
            )
            QMessageBox.warning(
                self,
                "Benchmark",
                str(error)
            )
    # =========================================================
    # SHUTDOWN
    # =========================================================

    def closeEvent(self, event):

        self.log_event(
            "DASHBOARD",
            "DASHBOARD_SHUTDOWN_STARTED"
        )

        try:
            if self.capture_running:
                self.stop_capture()
        except Exception as error:
            self.log_event(
                "DASHBOARD",
                "CAPTURE_SHUTDOWN_FAILED",
                {"error": str(error)},
                "WARNING"
            )

        try:
            if self.stats_timer.isActive():
                self.stats_timer.stop()
        except Exception:
            pass

        for window in (
            self.vision_window,
            self.architecture_window,
            self.soc_terminal,
            self.laboratory_window,
            self.digital_logic_window,
            self.ai_intelligence_window,
            self.benchmark_window,
            self.system_self_test_window,
        ):
            try:
                if window is not None:
                    window.close()
            except Exception:
                pass

        self.log_event(
            "DASHBOARD",
            "DASHBOARD_SHUTDOWN_COMPLETED"
        )

        event.accept()


# ============================================================
# APPLICATION ENTRY POINT
# ============================================================

if __name__ == "__main__":

    app = QApplication(sys.argv)

    window = DashboardWindow()
    window.show()

    sys.exit(app.exec())
