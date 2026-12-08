from __future__ import annotations

import json
import importlib
import os
import shutil
import subprocess
from pathlib import Path

from PySide6.QtCore import QTimer
from PySide6.QtGui import QColor
from PySide6.QtWidgets import (
    QMainWindow, QWidget, QVBoxLayout, QHBoxLayout,
    QGridLayout, QLabel, QPushButton, QFrame,
    QTabWidget, QTableWidget, QTableWidgetItem,
    QHeaderView, QPlainTextEdit, QLineEdit,
    QComboBox, QGroupBox, QFormLayout, QFileDialog, QScrollArea
)


BG = "#080e1b"
PANEL = "#111c2e"
CYAN = "#38bdf8"
GREEN = "#22c55e"
ORANGE = "#f59e0b"
RED = "#ef4444"
TEXT = "#e2e8f0"
MUTED = "#94a3b8"


class ArchitectureWindow(QMainWindow):

    def __init__(self, monitor=None, parent=None):
        super().__init__(parent)

        self.monitor = monitor
        self.controller = self._load_controller()
        self.logger = getattr(self.controller, "logger", None)

        self.cpu = self._get_component("cpu")
        self.memory = self._get_component("memory")
        self.stack = self._get_component("stack")
        self.heap = self._get_component("heap")
        self.logic = self._get_component("digital_logic")
        self.pipeline = self._get_component("pipeline")
        self.bus = self._get_component("bus")

        self.nasm_source_path = None
        self.nasm_build_dir = (
            Path(__file__).resolve().parents[1]
            / "build"
            / "assembly_lab"
        )

        self.setWindowTitle(
            "AEGIS AI | Computer Architecture Laboratory"
        )
        self.resize(1250, 850)
        self.setMinimumSize(950, 650)

        self._build_ui()

        self.tabs.currentChanged.connect(self._on_tab_changed)

        self._refresh_all()

        self.refresh_timer = QTimer(self)
        self.refresh_timer.timeout.connect(self._refresh_all)
        self.refresh_timer.start(2000)

        self._log_live(
            "ARCHITECTURE",
            "ARCHITECTURE_WINDOW_INITIALIZED",
            {
                "cpu": self.cpu is not None,
                "memory": self.memory is not None,
                "stack": self.stack is not None,
                "heap": self.heap is not None,
                "digital_logic": self.logic is not None,
                "pipeline": self.pipeline is not None,
                "bus": self.bus is not None
            }
        )

        self._on_tab_changed(self.tabs.currentIndex())

    # =====================================================
    # COMPONENT ACCESS
    # =====================================================

    @staticmethod
    def _load_controller():
        try:
            module = importlib.import_module(
                "core.aegis_controller"
            )
            return getattr(module, "controller", None)

        except Exception as exc:
            print(
                f"[ARCHITECTURE] Controller load failed: {exc}",
                flush=True
            )
            return None

    def _get_component(self, name):
        if self.controller is None:
            return None

        components = getattr(
            self.controller, "components", {}
        )

        if isinstance(components, dict):
            return components.get(name)

        return getattr(self.controller, name, None)

    def _log_live(
        self,
        module,
        event,
        details=None,
        severity="NORMAL"
    ):
        details = details or {}

        if not isinstance(details, dict):
            details = {"message": str(details)}

        payload = {
            "source": "LAB",
            "analysis_source": "LAB",
            "module": module,
            "details": details
        }

        if severity == "ERROR":
            severity = "WARNING"

        try:
            if self.logger is not None:
                self.logger.log_event(
                    event_type=event,
                    severity=severity,
                    details=payload
                )
            else:
                print(
                    f"[AEGIS][{module}][{severity}] {event} | "
                    f"{json.dumps(details, ensure_ascii=False, default=str)}",
                    flush=True
                )

        except Exception as exc:
            print(
                f"[AEGIS LIVE LOG ERROR] "
                f"{type(exc).__name__}: {exc}",
                flush=True
            )

    def _on_tab_changed(self, index):
        if index < 0 or index >= self.tabs.count():
            return

        tab_name = self.tabs.tabText(index)

        self._log_live(
            "ARCHITECTURE",
            "ARCHITECTURE_TAB_OPENED",
            {
                "tab": tab_name,
                "index": index
            }
        )

    def _controller_call(self, method, *args, **kwargs):
        if self.controller is None:
            raise RuntimeError(
                "AEGIS Controller kullanÄ±lamÄ±yor."
            )

        function = getattr(self.controller, method, None)

        if not callable(function):
            raise AttributeError(
                f"Controller.{method} metodu bulunamadÄ±."
            )

        return function(*args, **kwargs)

    @staticmethod
    def _call(obj, method, *args, **kwargs):
        function = getattr(obj, method, None)

        if not callable(function):
            raise AttributeError(
                f"{type(obj).__name__}.{method} bulunamadÄ±."
            )

        return function(*args, **kwargs)

    @staticmethod
    def _format(value):
        return json.dumps(
            value,
            indent=4,
            ensure_ascii=False,
            default=str
        )

    @staticmethod
    def _parse_operand(value):
        value = str(value).strip()

        if not value:
            return 0

        try:
            return int(value, 0)
        except ValueError:
            return value

    # =====================================================
    # MAIN UI
    # =====================================================

    def _build_ui(self):
        central = QWidget()
        self.setCentralWidget(central)

        root = QVBoxLayout(central)
        root.setContentsMargins(18, 16, 18, 16)
        root.setSpacing(12)

        header = QHBoxLayout()

        title = QLabel("COMPUTER ARCHITECTURE LAB")
        title.setStyleSheet(
            f"font-size:24px;font-weight:900;color:{CYAN};"
        )

        self.system_label = QLabel("INITIALIZING")
        self.system_label.setStyleSheet(
            f"color:{ORANGE};font-weight:bold;"
        )

        header.addWidget(title)
        header.addStretch()
        header.addWidget(self.system_label)
        root.addLayout(header)

        subtitle = QLabel(
            "x86-64 ISA | CPU | ALU | MEMORY | PIPELINE | "
            "BUS ARCHITECTURE | DIGITAL LOGIC"
        )
        subtitle.setStyleSheet(
            f"color:{MUTED};font-size:12px;"
        )
        root.addWidget(subtitle)

        self.tabs = QTabWidget()
        root.addWidget(self.tabs)

        self._build_overview_tab()
        self._build_cpu_tab()
        self._build_assembly_tab()
        self._build_nasm_tab()
        self._build_logic_tab()
        self._build_memory_tab()
        self._build_pipeline_tab()
        self._build_cpu_visualizer_tab()
        self._build_bus_tab()

        self.setStyleSheet(f"""
            QMainWindow, QWidget {{
                background:{BG};
                color:{TEXT};
                font-family:Segoe UI;
                font-size:13px;
            }}
            QLabel {{
                min-height:22px;
                padding:2px;
            }}
            QPushButton {{
                min-height:38px;
                padding:7px 12px;
                font-size:13px;
            }}
            QLineEdit, QComboBox {{
                min-height:34px;
                padding:5px 9px;
                font-size:13px;
            }}
            QPlainTextEdit {{
                font-size:13px;
                padding:7px;
            }}
            QFrame#panel, QGroupBox {{
                background:{PANEL};
                border:1px solid #263449;
                border-radius:7px;
                margin-top:8px;
            }}
            QGroupBox {{
                font-weight:bold;
                padding:10px;
            }}
            QGroupBox::title {{
                subcontrol-origin:margin;
                left:10px;
                padding:0 5px;
                color:{CYAN};
            }}
            QPushButton {{
                background:#1d4ed8;
                color:white;
                border:0;
                border-radius:5px;
                padding:8px 13px;
                font-weight:bold;
            }}
            QPushButton:hover {{ background:#2563eb; }}
            QLineEdit, QComboBox, QPlainTextEdit {{
                background:#050b14;
                color:{TEXT};
                border:1px solid #334155;
                border-radius:5px;
                padding:7px;
            }}
            QTableWidget {{
                background:#0b1424;
                alternate-background-color:#111c2e;
                gridline-color:#263449;
                border:1px solid #263449;
            }}
            QHeaderView::section {{
                background:#17243a;
                color:{CYAN};
                padding:8px;
                border:0;
                font-weight:bold;
            }}
            QTabWidget::pane {{
                border:1px solid #263449;
            }}
            QTabBar::tab {{
                background:#17243a;
                color:{TEXT};
                padding:10px 15px;
            }}
            QTabBar::tab:selected {{
                background:#1d4ed8;
            }}
        """)

    # =====================================================
    # OVERVIEW
    # =====================================================

    def _build_overview_tab(self):
        page = QWidget()
        layout = QVBoxLayout(page)

        grid = QGridLayout()
        self.overview_values = {}

        cards = [
            ("CPU", "cpu"),
            ("MEMORY", "memory"),
            ("DIGITAL LOGIC", "digital_logic"),
            ("PIPELINE", "pipeline"),
            ("SYSTEM BUS", "bus"),
        ]

        for index, (title, key) in enumerate(cards):
            frame = QFrame()
            frame.setObjectName("panel")
            box = QVBoxLayout(frame)

            name = QLabel(title)
            name.setStyleSheet(
                f"color:{MUTED};font-size:11px;font-weight:bold;"
            )

            value = QLabel("CHECKING")
            value.setStyleSheet(
                f"color:{ORANGE};font-size:19px;font-weight:900;"
            )

            box.addWidget(name)
            box.addWidget(value)

            self.overview_values[key] = value
            grid.addWidget(frame, index // 3, index % 3)

        layout.addLayout(grid)

        architecture = QGroupBox(
            "COMPUTER ARCHITECTURE COMPONENTS"
        )
        form = QFormLayout(architecture)

        components = [
            "Instruction Set Architecture",
            "Fetch - Decode - Execute",
            "Register File and Flags",
            "Stack Pointer / Base Pointer",
            "Addressing Modes",
            "RAM / Cache Hierarchy",
            "Control Unit / Micro-operations",
            "Pipeline / Hazard Detection",
            "Data / Address / Control Bus",
            "Interrupt / I/O",
        ]

        for component in components:
            label = QLabel("ARCHITECTURE AREA")
            label.setStyleSheet(f"color:{GREEN};")
            form.addRow(component, label)

        layout.addWidget(architecture)

        self.overview_output = QPlainTextEdit()
        self.overview_output.setReadOnly(True)
        self.overview_output.setMaximumHeight(180)
        layout.addWidget(self.overview_output)

        self.tabs.addTab(page, "OVERVIEW")

    # =====================================================
    # CPU TAB
    # =====================================================

    def _build_cpu_tab(self):
        page = QWidget()
        layout = QVBoxLayout(page)

        title = QLabel("64-BIT REGISTER FILE")
        title.setStyleSheet(
            f"font-size:16px;font-weight:bold;color:{CYAN};"
        )
        layout.addWidget(title)

        self.register_table = QTableWidget()
        self.register_table.setColumnCount(2)
        self.register_table.setHorizontalHeaderLabels(
            ["REGISTER", "VALUE"]
        )
        self.register_table.horizontalHeader().setSectionResizeMode(
            QHeaderView.ResizeMode.Stretch
        )
        self.register_table.setEditTriggers(
            QTableWidget.EditTrigger.NoEditTriggers
        )
        layout.addWidget(self.register_table)

        flags_group = QGroupBox("CPU FLAGS")
        flags_layout = QGridLayout(flags_group)

        self.flag_values = {}

        for index, flag in enumerate(
            ["CF", "ZF", "SF", "OF", "PF"]
        ):
            label = QLabel(f"{flag}:")
            value = QLabel("0")
            value.setStyleSheet(
                f"color:{CYAN};font-weight:bold;"
            )
            flags_layout.addWidget(label, 0, index)
            flags_layout.addWidget(value, 1, index)
            self.flag_values[flag] = value

        layout.addWidget(flags_group)

        self.cpu_output = QPlainTextEdit()
        self.cpu_output.setReadOnly(True)
        self.cpu_output.setMaximumHeight(130)
        layout.addWidget(self.cpu_output)

        self.tabs.addTab(page, "CPU / REGISTERS")

    # =====================================================
    # ASSEMBLY TAB
    # =====================================================

    def _build_assembly_tab(self):
        page = QWidget()
        layout = QVBoxLayout(page)

        description = QLabel(
            "AEGIS x86-64 Assembly execution interface"
        )
        description.setStyleSheet(
            f"color:{CYAN};font-weight:bold;"
        )
        layout.addWidget(description)

        self.assembly_opcode = QComboBox()
        self.assembly_opcode.addItems([
            "MOV",
            "ADD", "SUB", "MUL", "DIV", "MOD",
            "AND", "OR", "XOR", "SHL", "SHR",
            "CMP", "TEST", "INC", "DEC",
            "NOT", "NEG",
        ])

        self.assembly_a = QLineEdit()
        self.assembly_a.setPlaceholderText(
            "Target register / Operand A (e.g. RAX)"
        )

        self.assembly_b = QLineEdit()
        self.assembly_b.setPlaceholderText(
            "Operand B (e.g. 20)"
        )

        layout.addWidget(QLabel("INSTRUCTION"))
        layout.addWidget(self.assembly_opcode)
        layout.addWidget(QLabel("OPERAND A"))
        layout.addWidget(self.assembly_a)
        layout.addWidget(QLabel("OPERAND B"))
        layout.addWidget(self.assembly_b)

        execute_button = QPushButton(
            "EXECUTE INSTRUCTION"
        )
        execute_button.clicked.connect(
            self.execute_instruction
        )
        layout.addWidget(execute_button)

        self.assembly_output = QPlainTextEdit()
        self.assembly_output.setReadOnly(True)
        layout.addWidget(self.assembly_output)

        note = QLabel(
            "Komutlar CPULab.run_instruction() metoduna "
            "gÃ¶nderilir. Ä°ÅŸlem doÄŸrudan CPU register dosyasÄ±nda "
            "gerÃ§ekleÅŸtirilir."
        )
        note.setWordWrap(True)
        note.setStyleSheet(
            f"color:{MUTED};font-size:12px;"
        )
        layout.addWidget(note)

        self.tabs.addTab(page, "ASSEMBLY / ISA")

    def execute_instruction(self):
        if self.cpu is None:
            self.assembly_output.setPlainText(
                "CPU modÃ¼lÃ¼ kullanÄ±lamÄ±yor."
            )
            self._log_live(
                "CPU_ASSEMBLY",
                "CPU_UNAVAILABLE",
                {},
                "WARNING"
            )
            return

        opcode = self.assembly_opcode.currentText()
        raw_a = self.assembly_a.text().strip()
        raw_b = self.assembly_b.text().strip()

        self._log_live(
            "CPU_ASSEMBLY",
            "CPU_INSTRUCTION_STARTED",
            {
                "opcode": opcode,
                "operand_a": raw_a,
                "operand_b": raw_b
            }
        )

        if not raw_a:
            self.assembly_output.setPlainText(
                "Operand A girilmelidir."
            )
            self._log_live(
                "CPU_ASSEMBLY",
                "CPU_INSTRUCTION_REJECTED",
                {"reason": "Operand A boÅŸ."},
                "WARNING"
            )
            return

        try:
            a = self._parse_operand(raw_a)
            b = self._parse_operand(raw_b) if raw_b else 0

            if opcode in ("INC", "DEC", "NOT", "NEG"):
                instruction = (opcode, str(a).upper())

            elif opcode in ("CMP", "TEST"):
                instruction = (opcode, a, b)

            else:
                instruction = (opcode, str(a).upper(), b)

            result = self._call(
                self.cpu,
                "run_instruction",
                instruction
            )

            self._log_live(
                "CPU_ASSEMBLY",
                "CPU_INSTRUCTION_EXECUTED",
                {
                    "instruction": instruction,
                    "result": result
                }
            )

            self.assembly_output.setPlainText(
                self._format({
                    "instruction": instruction,
                    "result": result
                })
            )

            self._refresh_cpu()

        except Exception as exc:
            self._log_live(
                "CPU_ASSEMBLY",
                "CPU_INSTRUCTION_FAILED",
                {
                    "opcode": opcode,
                    "operand_a": raw_a,
                    "operand_b": raw_b,
                    "error": f"{type(exc).__name__}: {exc}"
                },
                "WARNING"
            )

            self.assembly_output.setPlainText(
                f"EXECUTION ERROR\n\n"
                f"{type(exc).__name__}: {exc}"
            )

    # =====================================================
    # NATIVE NASM x86-64 LAB
    # =====================================================

    def _build_nasm_tab(self):
        """GerÃ§ek NASM derleme/baÄŸlama/Ã§alÄ±ÅŸtÄ±rma arayÃ¼zÃ¼.

        Bu sekme native Windows x64 object/executable Ã¼retir.
        CPU / REGISTERS sekmesindeki CPULab ise mimari simÃ¼lasyondur;
        native exe register izleme ile karÄ±ÅŸtÄ±rÄ±lmaz.
        """
        page = QWidget()
        layout = QVBoxLayout(page)

        title = QLabel("NATIVE x86-64 ASSEMBLY | NASM TOOLCHAIN")
        title.setStyleSheet(
            f"font-size:16px;font-weight:bold;color:{CYAN};"
        )
        layout.addWidget(title)

        info = QLabel(
            "NASM ile gerÃ§ek Win64 object dosyasÄ± Ã¼retir. "
            "Ä°steÄŸe baÄŸlÄ± olarak GCC ile EXE baÄŸlar ve Ã§alÄ±ÅŸtÄ±rÄ±r. "
            "Makine kodu/disassembly Ã§Ä±ktÄ±sÄ± aÅŸaÄŸÄ±da gÃ¶sterilir."
        )
        info.setWordWrap(True)
        info.setStyleSheet(f"color:{MUTED};")
        layout.addWidget(info)

        self.nasm_editor = QPlainTextEdit()
        self.nasm_editor.setPlaceholderText(
            "global main\n"
            "section .text\n"
            "main:\n"
            "    mov eax, 42\n"
            "    ret\n"
        )
        self.nasm_editor.setPlainText(
            "global main\n"
            "section .text\n"
            "main:\n"
            "    mov eax, 42\n"
            "    ret\n"
        )
        self.nasm_editor.setMinimumHeight(220)
        layout.addWidget(self.nasm_editor, 3)

        buttons = QGridLayout()
        actions = [
            ("OPEN .ASM", self.open_nasm_source),
            ("SAVE .ASM", self.save_nasm_source),
            ("ASSEMBLE .OBJ", self.assemble_nasm),
            ("BUILD .EXE", self.build_nasm_executable),
            ("RUN .EXE", self.run_nasm_executable),
            ("DISASSEMBLE", self.disassemble_nasm_object),
            ("NATIVE STEP TRACE", self.native_step_trace),
            ("RUN TEST SUITE", self.run_assembly_test_suite),
        ]

        for index, (label, callback) in enumerate(actions):
            button = QPushButton(label)
            button.clicked.connect(callback)
            buttons.addWidget(button, index // 3, index % 3)

        layout.addLayout(buttons)

        self.nasm_status = QLabel("NASM TOOLCHAIN: NOT CHECKED")
        self.nasm_status.setStyleSheet(
            f"color:{ORANGE};font-weight:bold;"
        )
        layout.addWidget(self.nasm_status)

        self.nasm_output = QPlainTextEdit()
        self.nasm_output.setReadOnly(True)
        self.nasm_output.setPlaceholderText(
            "Derleme, baÄŸlama, Ã§alÄ±ÅŸtÄ±rma, makine kodu ve hata Ã§Ä±ktÄ±larÄ± burada gÃ¶rÃ¼nÃ¼r."
        )
        layout.addWidget(self.nasm_output, 2)

        self.tabs.addTab(page, "NATIVE NASM")

        nasm = self._find_tool("nasm")
        gcc = self._find_tool("gcc")
        self.nasm_status.setText(
            f"NASM: {'FOUND' if nasm else 'NOT FOUND'} | "
            f"GCC: {'FOUND' if gcc else 'NOT FOUND'}"
        )
        self.nasm_status.setStyleSheet(
            f"color:{GREEN if nasm else ORANGE};font-weight:bold;"
        )

    @staticmethod
    def _find_tool(name):
        """PATH ve yaygÄ±n MSYS2/Windows konumlarÄ±nda araÃ§ arar."""
        found = shutil.which(name)
        if found:
            return found

        candidates = []
        if os.name == "nt":
            candidates.extend([
                Path(r"C:\msys64\mingw64\bin") / f"{name}.exe",
                Path(r"C:\msys64\ucrt64\bin") / f"{name}.exe",
                Path(r"C:\msys64\usr\bin") / f"{name}.exe",
                Path(r"C:\Program Files\NASM") / f"{name}.exe",
            ])

        for candidate in candidates:
            if candidate.is_file():
                return str(candidate)

        return None

    def _nasm_prepare_source(self):
        self.nasm_build_dir.mkdir(parents=True, exist_ok=True)
        source = self.nasm_build_dir / "program.asm"
        source.write_text(
            self.nasm_editor.toPlainText(),
            encoding="utf-8"
        )
        return source

    def _nasm_process(self, command, timeout=30):
        try:
            completed = subprocess.run(
                command,
                cwd=str(self.nasm_build_dir),
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
                timeout=timeout,
                check=False
            )
            return completed

        except subprocess.TimeoutExpired as exc:
            raise RuntimeError(
                f"Komut zaman aÅŸÄ±mÄ±na uÄŸradÄ± ({timeout} saniye): {command[0]}"
            ) from exc

        except OSError as exc:
            raise RuntimeError(
                f"Harici araÃ§ baÅŸlatÄ±lamadÄ±: {exc}"
            ) from exc

    def open_nasm_source(self):
        path, _ = QFileDialog.getOpenFileName(
            self,
            "NASM Assembly DosyasÄ± AÃ§",
            str(Path.home()),
            "Assembly Files (*.asm *.s *.nasm);;All Files (*)"
        )

        if not path:
            return

        try:
            self.nasm_editor.setPlainText(
                Path(path).read_text(
                    encoding="utf-8",
                    errors="replace"
                )
            )

            self.nasm_source_path = Path(path)

            self.nasm_output.setPlainText(
                f"Dosya aÃ§Ä±ldÄ±:\n{path}"
            )

            self._log_live(
                "ASSEMBLY",
                "NASM_SOURCE_OPENED",
                {"path": path}
            )

        except Exception as exc:
            self.nasm_output.setPlainText(
                f"DOSYA AÃ‡MA HATASI\n{type(exc).__name__}: {exc}"
            )

            self._log_live(
                "ASSEMBLY",
                "NASM_SOURCE_OPEN_FAILED",
                {
                    "path": path,
                    "error": str(exc)
                },
                "WARNING"
            )

    def save_nasm_source(self):
        initial = (
            str(self.nasm_source_path)
            if self.nasm_source_path
            else str(Path.home() / "aegis_program.asm")
        )

        path, _ = QFileDialog.getSaveFileName(
            self,
            "NASM Assembly DosyasÄ±nÄ± Kaydet",
            initial,
            "Assembly Files (*.asm);;All Files (*)"
        )

        if not path:
            return

        target = Path(path)

        if target.suffix.lower() != ".asm":
            target = target.with_suffix(".asm")

        try:
            target.write_text(
                self.nasm_editor.toPlainText(),
                encoding="utf-8"
            )

            self.nasm_source_path = target

            self.nasm_output.setPlainText(
                f"Dosya kaydedildi:\n{target}"
            )

            self._log_live(
                "ASSEMBLY",
                "NASM_SOURCE_SAVED",
                {"path": str(target)}
            )

        except Exception as exc:
            self.nasm_output.setPlainText(
                f"DOSYA KAYDETME HATASI\n{type(exc).__name__}: {exc}"
            )

            self._log_live(
                "ASSEMBLY",
                "NASM_SOURCE_SAVE_FAILED",
                {
                    "path": str(target),
                    "error": str(exc)
                },
                "WARNING"
            )

    def assemble_nasm(self):
        nasm = self._find_tool("nasm")

        if not nasm:
            message = (
                "NASM bulunamadÄ±. NASM kurulumunu yapÄ±n veya "
                "nasm.exe dosyasÄ±nÄ±n bulunduÄŸu klasÃ¶rÃ¼ PATH'e ekleyin."
            )

            self.nasm_output.setPlainText(message)
            self.nasm_status.setText("NASM: NOT FOUND")

            self._log_live(
                "ASSEMBLY",
                "NASM_TOOLCHAIN_UNAVAILABLE",
                {"tool": "nasm"},
                "WARNING"
            )
            return False

        try:
            source = self._nasm_prepare_source()
            obj = self.nasm_build_dir / "program.obj"
            listing = self.nasm_build_dir / "program.lst"

            command = [
                nasm,
                "-f", "win64",
                "-g", "-F", "dwarf",
                "-l", str(listing),
                "-o", str(obj),
                str(source)
            ]

            self._log_live(
                "ASSEMBLY",
                "NASM_ASSEMBLY_STARTED",
                {
                    "source": str(source),
                    "format": "win64"
                }
            )

            result = self._nasm_process(command)

            output = [
                f"NASM EXIT CODE: {result.returncode}",
                f"OBJECT: {obj}",
                f"LISTING: {listing}",
            ]

            if result.stdout.strip():
                output.extend([
                    "",
                    "STDOUT:",
                    result.stdout.strip()
                ])

            if result.stderr.strip():
                output.extend([
                    "",
                    "STDERR:",
                    result.stderr.strip()
                ])

            if result.returncode != 0 or not obj.exists():
                self.nasm_output.setPlainText(
                    "\n".join(output)
                )

                self._log_live(
                    "ASSEMBLY",
                    "NASM_ASSEMBLY_FAILED",
                    {
                        "returncode": result.returncode,
                        "stderr": result.stderr
                    },
                    "WARNING"
                )
                return False

            output.extend([
                "",
                "RESULT: OBJECT FILE CREATED"
            ])

            if listing.exists():
                output.extend([
                    "",
                    "ASSEMBLER LISTING:",
                    listing.read_text(
                        encoding="utf-8",
                        errors="replace"
                    )[:18000]
                ])

            self.nasm_output.setPlainText(
                "\n".join(output)
            )

            self.nasm_status.setText(
                "NASM: ASSEMBLY SUCCESS"
            )
            self.nasm_status.setStyleSheet(
                f"color:{GREEN};font-weight:bold;"
            )

            self._log_live(
                "ASSEMBLY",
                "NASM_ASSEMBLY_COMPLETED",
                {
                    "object": str(obj),
                    "listing": str(listing),
                    "object_size": obj.stat().st_size
                }
            )

            return True

        except Exception as exc:
            self.nasm_output.setPlainText(
                f"ASSEMBLY ERROR\n{type(exc).__name__}: {exc}"
            )

            self._log_live(
                "ASSEMBLY",
                "NASM_ASSEMBLY_EXCEPTION",
                {
                    "error": f"{type(exc).__name__}: {exc}"
                },
                "WARNING"
            )

            return False

    def build_nasm_executable(self):
        if not self.assemble_nasm():
            return False

        gcc = self._find_tool("gcc")

        if not gcc:
            message = (
                "NASM object dosyasÄ± Ã¼retildi; ancak EXE oluÅŸturmak iÃ§in "
                "GCC bulunamadÄ±. MSYS2 MinGW-w64 GCC kurup PATH'e ekleyin."
            )

            self.nasm_output.appendPlainText(
                "\n" + message
            )

            self._log_live(
                "ASSEMBLY",
                "NASM_LINKER_UNAVAILABLE",
                {"tool": "gcc"},
                "WARNING"
            )

            return False

        obj = self.nasm_build_dir / "program.obj"
        exe = self.nasm_build_dir / "program.exe"

        try:
            command = [
                gcc,
                "-m64",
                str(obj),
                "-o",
                str(exe)
            ]

            result = self._nasm_process(command)

            output = [
                f"GCC EXIT CODE: {result.returncode}",
                f"EXECUTABLE: {exe}",
            ]

            if result.stdout.strip():
                output.extend([
                    "",
                    "STDOUT:",
                    result.stdout.strip()
                ])

            if result.stderr.strip():
                output.extend([
                    "",
                    "STDERR:",
                    result.stderr.strip()
                ])

            if result.returncode != 0 or not exe.exists():
                self.nasm_output.appendPlainText(
                    "\n" + "\n".join(output)
                )

                self._log_live(
                    "ASSEMBLY",
                    "NASM_LINK_FAILED",
                    {
                        "returncode": result.returncode,
                        "stderr": result.stderr
                    },
                    "WARNING"
                )

                return False

            self.nasm_output.appendPlainText(
                "\n\n"
                + "\n".join(output)
                + "\nRESULT: EXECUTABLE CREATED"
            )

            self._log_live(
                "ASSEMBLY",
                "NASM_EXECUTABLE_BUILT",
                {
                    "executable": str(exe),
                    "size": exe.stat().st_size
                }
            )

            return True

        except Exception as exc:
            self.nasm_output.appendPlainText(
                f"\nLINK ERROR\n{type(exc).__name__}: {exc}"
            )

            self._log_live(
                "ASSEMBLY",
                "NASM_LINK_EXCEPTION",
                {
                    "error": f"{type(exc).__name__}: {exc}"
                },
                "WARNING"
            )

            return False

    def run_nasm_executable(self):
        if not self.build_nasm_executable():
            return

        exe = self.nasm_build_dir / "program.exe"

        try:
            result = self._nasm_process(
                [str(exe)],
                timeout=10
            )

            output = [
                "NATIVE x86-64 EXECUTION",
                f"EXIT CODE: {result.returncode}",
                f"EXECUTABLE: {exe}",
            ]

            if result.stdout.strip():
                output.extend([
                    "",
                    "STDOUT:",
                    result.stdout.rstrip()
                ])

            if result.stderr.strip():
                output.extend([
                    "",
                    "STDERR:",
                    result.stderr.rstrip()
                ])

            if not result.stdout.strip() and not result.stderr.strip():
                output.extend([
                    "",
                    "Program tamamlandÄ±. Konsol Ã§Ä±ktÄ±sÄ± Ã¼retmedi."
                ])

            self.nasm_output.appendPlainText(
                "\n\n" + "\n".join(output)
            )

            self._log_live(
                "ASSEMBLY",
                "NASM_EXECUTABLE_RAN",
                {
                    "executable": str(exe),
                    "returncode": result.returncode,
                    "stdout": result.stdout,
                    "stderr": result.stderr
                },
                "NORMAL" if result.returncode == 0 else "WARNING"
            )

        except Exception as exc:
            self.nasm_output.appendPlainText(
                f"\nEXECUTION ERROR\n{type(exc).__name__}: {exc}"
            )

            self._log_live(
                "ASSEMBLY",
                "NASM_EXECUTION_FAILED",
                {
                    "error": f"{type(exc).__name__}: {exc}"
                },
                "WARNING"
            )

    def disassemble_nasm_object(self):
        if not self.assemble_nasm():
            return

        objdump = self._find_tool("objdump")
        objcopy = self._find_tool("objcopy")
        obj = self.nasm_build_dir / "program.obj"

        output = []

        if objdump:
            command = [
                objdump,
                "-d",
                "-Mintel",
                str(obj)
            ]

            result = self._nasm_process(command)

            output.extend([
                "DISASSEMBLY:",
                result.stdout
                or result.stderr
                or "Disassembly Ã§Ä±ktÄ±sÄ± Ã¼retilemedi."
            ])

        else:
            output.append(
                "objdump bulunamadÄ±; NASM listing dosyasÄ± kullanÄ±labilir."
            )

        if objcopy:
            binary = self.nasm_build_dir / "program_text.bin"

            command = [
                objcopy,
                "-O", "binary",
                "--only-section=.text",
                str(obj),
                str(binary)
            ]

            result = self._nasm_process(command)

            if result.returncode == 0 and binary.exists():
                data = binary.read_bytes()

                hex_lines = [
                    " ".join(
                        f"{byte:02X}"
                        for byte in data[i:i + 16]
                    )
                    for i in range(0, len(data), 16)
                ]

                output.extend([
                    "",
                    f".TEXT MACHINE CODE ({len(data)} BYTES):",
                    "\n".join(hex_lines)
                    if hex_lines
                    else "(empty .text section)"
                ])

            elif result.stderr.strip():
                output.extend([
                    "",
                    "OBJCOPY:",
                    result.stderr.strip()
                ])

        else:
            output.extend([
                "",
                "objcopy bulunamadÄ±; ham .text baytlarÄ± Ã§Ä±karÄ±lamadÄ±."
            ])

        self.nasm_output.appendPlainText(
            "\n\n" + "\n".join(output)
        )

        self._log_live(
            "ASSEMBLY",
            "NASM_DISASSEMBLY_VIEWED",
            {
                "object": str(obj),
                "objdump_available": bool(objdump),
                "objcopy_available": bool(objcopy)
            }
        )

    def native_step_trace(self):
        """GDB ile native x64 programÄ±nda gerÃ§ek adÄ±m izleme."""
        gdb = self._find_tool("gdb")

        if not gdb:
            self.nasm_output.appendPlainText(
                "\nNATIVE STEP TRACE unavailable: GDB not found. "
                "Install MinGW-w64 GDB and add its bin directory to PATH."
            )

            self._log_live(
                "ASSEMBLY",
                "GDB_NOT_FOUND",
                {},
                "WARNING"
            )
            return

        if not self.build_nasm_executable():
            return

        exe = self.nasm_build_dir / "program.exe"
        script = self.nasm_build_dir / "step_trace.gdb"
        steps = 20

        commands = [
            "set pagination off",
            "set confirm off",
            "set disassembly-flavor intel",
            "set print elements 0",
            "break main",
            "run",
            'printf "\\n===== NATIVE X86-64 STEP TRACE =====\\n"',
        ]

        for index in range(steps):
            commands.extend([
                f'printf "\\n--- STEP {index + 1} ---\\n"',
                'printf "RIP / NEXT INSTRUCTION: "',
                "x/i $pc",
                "info registers rax rbx rcx rdx rsi rdi rbp rsp rip eflags",
                "stepi",
            ])

        commands.extend([
            'printf "\\n===== TRACE FINISHED =====\\n"',
            "info registers rax rbx rcx rdx rip rsp eflags",
            "quit",
        ])

        script.write_text(
            "\n".join(commands) + "\n",
            encoding="utf-8"
        )

        try:
            result = self._nasm_process(
                [
                    gdb,
                    "--quiet",
                    "--batch",
                    "--command",
                    str(script),
                    str(exe)
                ],
                timeout=30
            )

            trace = result.stdout or ""

            if result.stderr.strip():
                trace += "\nGDB STDERR:\n" + result.stderr

            if result.returncode != 0 and not trace.strip():
                trace = (
                    f"GDB failed with exit code {result.returncode}"
                )

            self.nasm_output.appendPlainText(
                "\n\n" + trace
            )

            self._log_live(
                "ASSEMBLY",
                "NATIVE_STEP_TRACE_COMPLETED",
                {
                    "executable": str(exe),
                    "gdb_returncode": result.returncode,
                    "trace_chars": len(trace)
                },
                "NORMAL" if result.returncode == 0 else "WARNING"
            )

        except Exception as exc:
            self.nasm_output.appendPlainText(
                f"\nGDB TRACE ERROR\n{type(exc).__name__}: {exc}"
            )

            self._log_live(
                "ASSEMBLY",
                "NATIVE_STEP_TRACE_FAILED",
                {
                    "error": f"{type(exc).__name__}: {exc}"
                },
                "WARNING"
            )

    def run_assembly_test_suite(self):
        """BeÅŸ baÄŸÄ±msÄ±z native NASM x64 testi derler ve Ã§alÄ±ÅŸtÄ±rÄ±r."""
        nasm = self._find_tool("nasm")
        gcc = self._find_tool("gcc")

        if not nasm or not gcc:
            missing = [
                name
                for name, path in (
                    ("NASM", nasm),
                    ("GCC", gcc)
                )
                if not path
            ]

            message = (
                    "Test suite cannot start; missing: "
                    + ", ".join(missing)
            )

            self.nasm_output.appendPlainText(
                "\n" + message
            )

            self._log_live(
                "ASSEMBLY",
                "ASSEMBLY_TEST_TOOLS_MISSING",
                {"missing": missing},
                "WARNING"
            )
            return

        tests = [
            (
                "MOV",
                "global main\nsection .text\nmain:\n"
                "    mov eax, 42\n"
                "    ret\n",
                42
            ),
            (
                "ADD",
                "global main\nsection .text\nmain:\n"
                "    mov eax, 20\n"
                "    add eax, 22\n"
                "    ret\n",
                42
            ),
            (
                "SUB",
                "global main\nsection .text\nmain:\n"
                "    mov eax, 50\n"
                "    sub eax, 8\n"
                "    ret\n",
                42
            ),
            (
                "XOR",
                "global main\nsection .text\nmain:\n"
                "    mov eax, 42\n"
                "    xor eax, 0\n"
                "    ret\n",
                42
            ),
            (
                "CMP_JNE",
                "global main\nsection .text\nmain:\n"
                "    mov eax, 1\n"
                "    cmp eax, 2\n"
                "    jne .not_equal\n"
                "    mov eax, 0\n"
                "    ret\n"
                ".not_equal:\n"
                "    mov eax, 42\n"
                "    ret\n",
                42
            ),
        ]

        results = []
        root = self.nasm_build_dir / "test_suite"
        root.mkdir(parents=True, exist_ok=True)

        self._log_live(
            "ASSEMBLY",
            "ASSEMBLY_TEST_SUITE_STARTED",
            {"test_count": len(tests)}
        )

        for name, source_text, expected in tests:
            test_dir = root / name.lower()
            test_dir.mkdir(parents=True, exist_ok=True)

            asm = test_dir / "test.asm"
            obj = test_dir / "test.obj"
            exe = test_dir / "test.exe"

            asm.write_text(
                source_text,
                encoding="utf-8"
            )

            try:
                assembled = subprocess.run(
                    [
                        nasm,
                        "-f", "win64",
                        "-o", str(obj),
                        str(asm)
                    ],
                    cwd=str(test_dir),
                    capture_output=True,
                    text=True,
                    encoding="utf-8",
                    errors="replace",
                    timeout=20
                )

                if assembled.returncode != 0 or not obj.exists():
                    detail = (
                            assembled.stderr.strip()
                            or "NASM compilation failed"
                    )

                    results.append(
                        (name, "FAIL", expected, None, detail)
                    )
                    continue

                linked = subprocess.run(
                    [
                        gcc,
                        "-m64",
                        str(obj),
                        "-o",
                        str(exe)
                    ],
                    cwd=str(test_dir),
                    capture_output=True,
                    text=True,
                    encoding="utf-8",
                    errors="replace",
                    timeout=20
                )

                if linked.returncode != 0 or not exe.exists():
                    detail = (
                            linked.stderr.strip()
                            or "GCC link failed"
                    )

                    results.append(
                        (name, "FAIL", expected, None, detail)
                    )
                    continue

                executed = subprocess.run(
                    [str(exe)],
                    cwd=str(test_dir),
                    capture_output=True,
                    text=True,
                    encoding="utf-8",
                    errors="replace",
                    timeout=10
                )

                actual = executed.returncode
                passed = actual == expected

                detail = (
                    "PASS"
                    if passed
                    else (
                            executed.stderr.strip()
                            or f"Expected {expected}, got {actual}"
                    )
                )

                results.append((
                    name,
                    "PASS" if passed else "FAIL",
                    expected,
                    actual,
                    detail
                ))

            except Exception as exc:
                results.append((
                    name,
                    "ERROR",
                    expected,
                    None,
                    f"{type(exc).__name__}: {exc}"
                ))

        passed_count = sum(
            1 for item in results
            if item[1] == "PASS"
        )

        lines = [
            "===== AEGIS NATIVE NASM TEST SUITE ====="
        ]

        for name, status, expected, actual, detail in results:
            lines.append(
                f"{name:10} | {status:5} | expected={expected} | "
                f"actual={actual} | {detail}"
            )

        lines.append(
            f"\nSUMMARY: {passed_count}/{len(tests)} TESTS PASSED"
        )

        report = "\n".join(lines)

        self.nasm_output.appendPlainText(
            "\n\n" + report
        )

        self._log_live(
            "ASSEMBLY",
            "ASSEMBLY_TEST_SUITE_COMPLETED",
            {
                "passed": passed_count,
                "total": len(tests),
                "results": [
                    {
                        "test": r[0],
                        "status": r[1],
                        "expected": r[2],
                        "actual": r[3],
                        "detail": r[4]
                    }
                    for r in results
                ]
            },
            "NORMAL" if passed_count == len(tests) else "WARNING"
        )

    # =====================================================
    # DIGITAL LOGIC TAB
    # =====================================================

    def _build_logic_tab(self):
        page = QWidget()
        layout = QVBoxLayout(page)

        controls = QGroupBox("DIGITAL LOGIC CIRCUITS")
        form = QGridLayout(controls)

        self.logic_operation = QComboBox()
        self.logic_operation.addItems([
            "MUX",
            "DEMUX",
            "DECODER",
            "ENCODER",
            "PRIORITY ENCODER",
            "ZERO DETECTOR",
            "SHIFT LEFT",
            "SHIFT RIGHT",
        ])

        self.logic_input = QLineEdit("1")
        self.logic_select = QLineEdit("0")

        form.addWidget(QLabel("COMPONENT"), 0, 0)
        form.addWidget(self.logic_operation, 0, 1)

        form.addWidget(QLabel("INPUT"), 1, 0)
        form.addWidget(self.logic_input, 1, 1)

        form.addWidget(QLabel("SELECT / SHIFT / BITS"), 2, 0)
        form.addWidget(self.logic_select, 2, 1)

        execute = QPushButton("RUN CIRCUIT")
        execute.clicked.connect(self.execute_logic)

        form.addWidget(execute, 3, 0, 1, 2)

        layout.addWidget(controls)

        self.logic_output = QPlainTextEdit()
        self.logic_output.setReadOnly(True)
        layout.addWidget(self.logic_output)

        self.tabs.addTab(page, "DIGITAL LOGIC")

    def execute_logic(self):
        if self.logic is None:
            self.logic_output.setPlainText(
                "DigitalLogicLab bulunamadÄ±."
            )

            self._log_live(
                "DIGITAL_LOGIC",
                "LOGIC_MODULE_UNAVAILABLE",
                {},
                "WARNING"
            )
            return

        component = self.logic_operation.currentText()
        raw_input = self.logic_input.text().strip()
        raw_select = self.logic_select.text().strip()

        self._log_live(
            "DIGITAL_LOGIC",
            "CIRCUIT_EXECUTION_STARTED",
            {
                "component": component,
                "input": raw_input,
                "select": raw_select
            }
        )

        try:
            select = int(raw_select or "0", 0)

            if component == "MUX":
                values = [
                    int(x.strip(), 0)
                    for x in raw_input.split(",")
                ]

                result = self._controller_call(
                    "execute_mux",
                    values,
                    select
                )

            elif component == "DEMUX":
                result = self._call(
                    self.logic,
                    "demux",
                    int(raw_input, 0),
                    select,
                    2
                )

            elif component == "DECODER":
                bits = select if select > 0 else 3

                result = self._controller_call(
                    "execute_decoder",
                    int(raw_input, 0),
                    bits
                )

            elif component == "ENCODER":
                values = [
                    int(x.strip(), 0)
                    for x in raw_input.split(",")
                ]

                result = self._controller_call(
                    "execute_encoder",
                    values
                )

            elif component == "PRIORITY ENCODER":
                values = [
                    int(x.strip(), 0)
                    for x in raw_input.split(",")
                ]

                result = self._controller_call(
                    "execute_encoder",
                    values,
                    priority=True
                )

            elif component == "ZERO DETECTOR":
                result = self._controller_call(
                    "execute_zero_detector",
                    int(raw_input, 0)
                )

            elif component == "SHIFT LEFT":
                result = self._call(
                    self.logic,
                    "shift_left",
                    int(raw_input, 0),
                    select
                )

            else:
                result = self._call(
                    self.logic,
                    "shift_right",
                    int(raw_input, 0),
                    select
                )

            output = {
                "component": component,
                "input": raw_input,
                "select": select,
                "result": result
            }

            self.logic_output.setPlainText(
                self._format(output)
            )

            self._log_live(
                "DIGITAL_LOGIC",
                "CIRCUIT_EXECUTED",
                output
            )

        except Exception as exc:
            self._log_live(
                "DIGITAL_LOGIC",
                "CIRCUIT_EXECUTION_FAILED",
                {
                    "component": component,
                    "input": raw_input,
                    "select": raw_select,
                    "error": f"{type(exc).__name__}: {exc}"
                },
                "WARNING"
            )

            self.logic_output.setPlainText(
                f"CIRCUIT ERROR\n\n"
                f"{type(exc).__name__}: {exc}"
            )

    # =====================================================
    # MEMORY TAB - RAM / CACHE / STACK / HEAP
    # =====================================================

    def _build_memory_tab(self):
        page = QWidget()
        layout = QVBoxLayout(page)

        title = QLabel("MEMORY MANAGEMENT LABORATORY")
        title.setStyleSheet(
            f"font-size:17px;font-weight:bold;color:{CYAN};"
        )
        layout.addWidget(title)

        description = QLabel(
            "RAM | L1/L2/L3 CACHE | STACK (SP/BP) | HEAP ALLOCATION"
        )
        description.setStyleSheet(f"color:{MUTED};")
        layout.addWidget(description)

        # RAM
        ram_group = QGroupBox("RAM - RANDOM ACCESS MEMORY")
        ram_layout = QGridLayout(ram_group)

        self.memory_address = QLineEdit("4096")
        self.memory_value = QLineEdit("12345")

        ram_layout.addWidget(QLabel("ADDRESS"), 0, 0)
        ram_layout.addWidget(self.memory_address, 0, 1)

        ram_layout.addWidget(QLabel("VALUE"), 1, 0)
        ram_layout.addWidget(self.memory_value, 1, 1)

        ram_write = QPushButton("WRITE RAM")
        ram_write.clicked.connect(
            lambda: self.memory_operation("write")
        )

        ram_read = QPushButton("READ RAM")
        ram_read.clicked.connect(
            lambda: self.memory_operation("read")
        )

        ram_layout.addWidget(ram_write, 2, 0)
        ram_layout.addWidget(ram_read, 2, 1)

        layout.addWidget(ram_group)

        # CACHE
        cache_group = QGroupBox("CACHE HIERARCHY")
        cache_layout = QVBoxLayout(cache_group)

        cache_info = QLabel(
            "L1 / L2 / L3 cache hit, miss, eviction ve kapasite bilgileri"
        )
        cache_info.setStyleSheet(f"color:{MUTED};")
        cache_layout.addWidget(cache_info)

        cache_button = QPushButton("REFRESH CACHE STATISTICS")
        cache_button.clicked.connect(
            self.refresh_cache_statistics
        )
        cache_layout.addWidget(cache_button)

        layout.addWidget(cache_group)

        # STACK
        stack_group = QGroupBox("STACK MEMORY - RSP / RBP")
        stack_layout = QGridLayout(stack_group)

        self.stack_value = QLineEdit("12345")
        self.stack_value.setPlaceholderText(
            "PUSH edilecek deÄŸer"
        )

        stack_layout.addWidget(QLabel("VALUE"), 0, 0)
        stack_layout.addWidget(self.stack_value, 0, 1)

        stack_push = QPushButton("PUSH")
        stack_push.clicked.connect(self.stack_push)

        stack_pop = QPushButton("POP")
        stack_pop.clicked.connect(self.stack_pop)

        stack_peek = QPushButton("PEEK")
        stack_peek.clicked.connect(self.stack_peek)

        stack_status_button = QPushButton("STACK STATUS")
        stack_status_button.clicked.connect(self.stack_status)

        stack_layout.addWidget(stack_push, 1, 0)
        stack_layout.addWidget(stack_pop, 1, 1)
        stack_layout.addWidget(stack_peek, 2, 0)
        stack_layout.addWidget(stack_status_button, 2, 1)

        layout.addWidget(stack_group)

        # HEAP
        heap_group = QGroupBox("HEAP MEMORY - DYNAMIC ALLOCATION")
        heap_layout = QGridLayout(heap_group)

        self.heap_size = QLineEdit("64")
        self.heap_size.setPlaceholderText("Allocation size")

        self.heap_address = QLineEdit("")
        self.heap_address.setPlaceholderText("Allocation address")

        self.heap_value = QLineEdit("987654")
        self.heap_value.setPlaceholderText("Data value")

        heap_layout.addWidget(QLabel("SIZE (BYTES)"), 0, 0)
        heap_layout.addWidget(self.heap_size, 0, 1)

        heap_layout.addWidget(QLabel("ADDRESS"), 1, 0)
        heap_layout.addWidget(self.heap_address, 1, 1)

        heap_layout.addWidget(QLabel("VALUE"), 2, 0)
        heap_layout.addWidget(self.heap_value, 2, 1)

        heap_allocate_button = QPushButton("ALLOCATE")
        heap_allocate_button.clicked.connect(self.heap_allocate)

        heap_write_button = QPushButton("WRITE")
        heap_write_button.clicked.connect(self.heap_write)

        heap_read_button = QPushButton("READ")
        heap_read_button.clicked.connect(self.heap_read)

        heap_free_button = QPushButton("FREE")
        heap_free_button.clicked.connect(self.heap_free)

        heap_status_button = QPushButton("HEAP STATUS")
        heap_status_button.clicked.connect(self.heap_status)

        heap_layout.addWidget(heap_allocate_button, 3, 0)
        heap_layout.addWidget(heap_write_button, 3, 1)
        heap_layout.addWidget(heap_read_button, 4, 0)
        heap_layout.addWidget(heap_free_button, 4, 1)
        heap_layout.addWidget(heap_status_button, 5, 0, 1, 2)

        layout.addWidget(heap_group)

        # VIRTUAL MEMORY / TLB
        virtual_group = QGroupBox("VIRTUAL MEMORY / TLB")
        virtual_layout = QGridLayout(virtual_group)

        self.virtual_address = QLineEdit("4096")
        self.virtual_value = QLineEdit("12345")
        self.virtual_value.setPlaceholderText("Write value")

        virtual_layout.addWidget(QLabel("VIRTUAL ADDRESS"), 0, 0)
        virtual_layout.addWidget(self.virtual_address, 0, 1)
        virtual_layout.addWidget(QLabel("VALUE"), 1, 0)
        virtual_layout.addWidget(self.virtual_value, 1, 1)

        virtual_translate_button = QPushButton("TRANSLATE ADDRESS")
        virtual_translate_button.clicked.connect(self.virtual_translate)

        virtual_read_button = QPushButton("VIRTUAL READ")
        virtual_read_button.clicked.connect(self.virtual_read)

        virtual_write_button = QPushButton("VIRTUAL WRITE")
        virtual_write_button.clicked.connect(self.virtual_write)

        virtual_table_button = QPushButton("PAGE TABLE")
        virtual_table_button.clicked.connect(self.virtual_page_table)

        virtual_tlb_button = QPushButton("CLEAR TLB")
        virtual_tlb_button.clicked.connect(self.virtual_clear_tlb)

        virtual_stats_button = QPushButton("VM / TLB STATISTICS")
        virtual_stats_button.clicked.connect(self.virtual_refresh_stats)

        virtual_layout.addWidget(virtual_translate_button, 2, 0)
        virtual_layout.addWidget(virtual_read_button, 2, 1)
        virtual_layout.addWidget(virtual_write_button, 3, 0)
        virtual_layout.addWidget(virtual_table_button, 3, 1)
        virtual_layout.addWidget(virtual_tlb_button, 4, 0)
        virtual_layout.addWidget(virtual_stats_button, 4, 1)

        layout.addWidget(virtual_group)
        # OUTPUT
        output_title = QLabel("MEMORY OPERATION CONSOLE")
        output_title.setStyleSheet(
            f"color:{CYAN};font-weight:bold;"
        )
        layout.addWidget(output_title)

        self.memory_output = QPlainTextEdit()
        self.memory_output.setReadOnly(True)
        self.memory_output.setMinimumHeight(150)

        layout.addWidget(self.memory_output, 1)

        memory_scroll = QScrollArea()
        memory_scroll.setWidgetResizable(True)
        memory_scroll.setFrameShape(QFrame.NoFrame)
        memory_scroll.setWidget(page)

        self.tabs.addTab(memory_scroll, "MEMORY / CACHE")

    # =====================================================
    # MEMORY OUTPUT AND ERROR HELPERS
    # =====================================================

    def _memory_show(self, title, result):
        output = {
            "operation": title,
            "result": result
        }

        self.memory_output.setPlainText(
            self._format(output)
        )

    def _memory_error(self, component, operation, exc):
        details = {
            "component": component,
            "operation": operation,
            "error": f"{type(exc).__name__}: {exc}"
        }

        self.memory_output.setPlainText(
            f"{component} ERROR\n\n"
            f"{type(exc).__name__}: {exc}"
        )

        self._log_live(
            component,
            f"{component}_OPERATION_FAILED",
            details,
            "WARNING"
        )

        # =====================================================
    # RAM READ / WRITE
    # =====================================================

    def memory_operation(self, operation):
        if self.memory is None:
            self.memory_output.setPlainText(
                "Memory modÃ¼lÃ¼ kullanÄ±lamÄ±yor."
            )
            self._log_live(
                "MEMORY",
                "MEMORY_MODULE_UNAVAILABLE",
                {"operation": operation},
                "WARNING"
            )
            return

        try:
            address = int(
                self.memory_address.text().strip(), 0
            )

            if address < 0:
                raise ValueError("Adres negatif olamaz.")

            if operation == "write":
                value = int(
                    self.memory_value.text().strip(), 0
                )

                result = self._controller_call(
                    "memory_write",
                    address,
                    value
                )

            elif operation == "read":
                result = self._controller_call(
                    "memory_read",
                    address
                )

            else:
                raise ValueError(
                    f"GeÃ§ersiz bellek iÅŸlemi: {operation}"
                )

            output = {
                "operation": operation,
                "address": hex(address),
                "result": result
            }

            self._memory_show(
                "RAM " + operation.upper(),
                output
            )

            self._log_live(
                "MEMORY",
                "RAM_OPERATION_COMPLETED",
                output
            )

        except Exception as exc:
            self._memory_error(
                "RAM",
                operation,
                exc
            )

# =====================================================
    # =====================================================
    # VIRTUAL MEMORY / TLB OPERATIONS
    # =====================================================

    def _virtual_address_value(self):
        return int(self.virtual_address.text().strip(), 0)

    def virtual_translate(self):
        try:
            address = self._virtual_address_value()
            result = self._call(self.memory, "translate", address)

            self._memory_show("VIRTUAL ADDRESS TRANSLATION", result)

            self._log_live(
                "MEMORY",
                "VIRTUAL_ADDRESS_TRANSLATED",
                result
            )

        except Exception as exc:
            self._memory_error("VIRTUAL MEMORY", "translate", exc)

    def virtual_read(self):
        try:
            address = self._virtual_address_value()

            result = self._call(
                self.memory,
                "virtual_read",
                address,
                8
            )

            self._memory_show("VIRTUAL READ", result)

            self._log_live(
                "MEMORY",
                "VIRTUAL_READ_COMPLETED",
                result
            )

        except Exception as exc:
            self._memory_error("VIRTUAL MEMORY", "read", exc)

    def virtual_write(self):
        try:
            address = self._virtual_address_value()
            value = int(self.virtual_value.text().strip(), 0)

            result = self._call(
                self.memory,
                "virtual_write",
                address,
                value,
                8
            )

            self._memory_show("VIRTUAL WRITE", result)

            self._log_live(
                "MEMORY",
                "VIRTUAL_WRITE_COMPLETED",
                result
            )

        except Exception as exc:
            self._memory_error("VIRTUAL MEMORY", "write", exc)

    def virtual_page_table(self):
        try:
            result = self._call(
                self.memory,
                "get_page_table"
            )

            self._memory_show(
                "VIRTUAL PAGE TABLE",
                result
            )

        except Exception as exc:
            self._memory_error("VIRTUAL MEMORY", "page_table", exc)

    def virtual_clear_tlb(self):
        try:
            result = self._call(
                self.memory,
                "clear_tlb"
            )

            self._memory_show(
                "TLB CLEARED",
                {
                    "result": result,
                    "tlb": "CLEARED"
                }
            )

        except Exception as exc:
            self._memory_error("VIRTUAL MEMORY", "clear_tlb", exc)

    def virtual_refresh_stats(self):
        try:
            statistics = self._call(
                self.memory,
                "statistics"
            )

            self._memory_show(
                "VIRTUAL MEMORY / TLB STATISTICS",
                statistics
            )

        except Exception as exc:
            self._memory_error("VIRTUAL MEMORY", "statistics", exc)
    # CACHE STATISTICS
    # =====================================================

    def refresh_cache_statistics(self):
        if self.memory is None:
            self._memory_show(
                "CACHE",
                {"error": "MemoryLab kullanÄ±lamÄ±yor."}
            )
            return

        try:
            statistics = self._call(
                self.memory,
                "statistics"
            )

            self._memory_show(
                "CACHE STATISTICS",
                statistics
            )

            self._log_live(
                "MEMORY",
                "CACHE_STATISTICS_REFRESHED",
                {"statistics": statistics}
            )

        except Exception as exc:
            self._memory_error(
                "CACHE",
                "statistics",
                exc
            )

    # =====================================================
    # STACK OPERATIONS
    # =====================================================

    def stack_push(self):
        if self.stack is None:
            self._memory_show(
                "STACK",
                {"error": "StackLab bulunamadÄ±."}
            )
            return

        try:
            value = self._parse_operand(
                self.stack_value.text()
            )

            if not isinstance(value, int):
                raise ValueError(
                    "STACK yalnÄ±zca sayÄ±sal deÄŸer kabul eder."
                )

            result = self._call(
                self.stack,
                "push",
                value
            )

            status = self._call(
                self.stack,
                "status"
            )

            output = {
                "operation": "PUSH",
                "value": value,
                "result": result,
                "stack_status": status
            }

            self._memory_show(
                "STACK PUSH",
                output
            )

            self._log_live(
                "STACK",
                "STACK_PUSH_COMPLETED",
                output
            )

            self._refresh_cpu()

        except Exception as exc:
            self._memory_error(
                "STACK",
                "push",
                exc
            )

    def stack_pop(self):
        if self.stack is None:
            self._memory_show(
                "STACK",
                {"error": "StackLab bulunamadÄ±."}
            )
            return

        try:
            result = self._call(
                self.stack,
                "pop"
            )

            status = self._call(
                self.stack,
                "status"
            )

            output = {
                "operation": "POP",
                "popped_value": result,
                "stack_status": status
            }

            self._memory_show(
                "STACK POP",
                output
            )

            self._log_live(
                "STACK",
                "STACK_POP_COMPLETED",
                output
            )

            self._refresh_cpu()

        except Exception as exc:
            self._memory_error(
                "STACK",
                "pop",
                exc
            )

    def stack_peek(self):
        if self.stack is None:
            self._memory_show(
                "STACK",
                {"error": "StackLab bulunamadÄ±."}
            )
            return

        try:
            result = self._call(
                self.stack,
                "peek"
            )

            status = self._call(
                self.stack,
                "status"
            )

            output = {
                "operation": "PEEK",
                "top_value": result,
                "stack_status": status
            }

            self._memory_show(
                "STACK PEEK",
                output
            )

            self._log_live(
                "STACK",
                "STACK_PEEK_COMPLETED",
                output
            )

        except Exception as exc:
            self._memory_error(
                "STACK",
                "peek",
                exc
            )

    def stack_status(self):
        if self.stack is None:
            self._memory_show(
                "STACK",
                {"error": "StackLab bulunamadÄ±."}
            )
            return

        try:
            result = self._call(
                self.stack,
                "status"
            )

            self._memory_show(
                "STACK STATUS",
                result
            )

            self._log_live(
                "STACK",
                "STACK_STATUS_READ",
                result
            )

        except Exception as exc:
            self._memory_error(
                "STACK",
                "status",
                exc
            )

    # =====================================================
    # HEAP OPERATIONS
    # =====================================================

    def heap_allocate(self):
        if self.heap is None:
            self._memory_show(
                "HEAP",
                {"error": "HeapLab bulunamadÄ±."}
            )
            return

        try:
            size = int(
                self.heap_size.text().strip(), 0
            )

            if size <= 0:
                raise ValueError(
                    "Allocation size sÄ±fÄ±rdan bÃ¼yÃ¼k olmalÄ±dÄ±r."
                )

            result = self._call(
                self.heap,
                "allocate",
                size
            )

            address = self._heap_extract_address(result)

            if address is not None:
                self.heap_address.setText(
                    hex(address)
                    if isinstance(address, int)
                    else str(address)
                )

            output = {
                "operation": "ALLOCATE",
                "requested_size": size,
                "allocated_address": address,
                "result": result
            }

            self._memory_show(
                "HEAP ALLOCATE",
                output
            )

            self._log_live(
                "HEAP",
                "HEAP_ALLOCATION_COMPLETED",
                output
            )

        except Exception as exc:
            self._memory_error(
                "HEAP",
                "allocate",
                exc
            )

    @staticmethod
    def _heap_extract_address(result):
        if isinstance(result, int):
            return result

        if isinstance(result, dict):
            for key in (
                    "address",
                    "ptr",
                    "pointer",
                    "start",
                    "allocated_address"
            ):
                value = result.get(key)

                if value is not None:
                    return value

        return None

    def _heap_get_address(self):
        raw = self.heap_address.text().strip()

        if not raw:
            raise ValueError(
                "Ã–nce ALLOCATE iÅŸlemi yapÄ±n veya adres girin."
            )

        address = int(raw, 0)

        if address < 0:
            raise ValueError(
                "Heap adresi negatif olamaz."
            )

        return address

    def heap_write(self):
        if self.heap is None:
            self._memory_show(
                "HEAP",
                {"error": "HeapLab bulunamadÄ±."}
            )
            return

        try:
            address = self._heap_get_address()

            value = int(
                self.heap_value.text().strip(), 0
            )

            result = self._call(
                self.heap,
                "write",
                address,
                value
            )

            output = {
                "operation": "WRITE",
                "address": hex(address),
                "value": value,
                "result": result
            }

            self._memory_show(
                "HEAP WRITE",
                output
            )

            self._log_live(
                "HEAP",
                "HEAP_WRITE_COMPLETED",
                output
            )

        except Exception as exc:
            self._memory_error(
                "HEAP",
                "write",
                exc
            )

    def heap_read(self):
        if self.heap is None:
            self._memory_show(
                "HEAP",
                {"error": "HeapLab bulunamadÄ±."}
            )
            return

        try:
            address = self._heap_get_address()

            result = self._call(
                self.heap,
                "read",
                address
            )

            output = {
                "operation": "READ",
                "address": hex(address),
                "value": result
            }

            self._memory_show(
                "HEAP READ",
                output
            )

            self._log_live(
                "HEAP",
                "HEAP_READ_COMPLETED",
                output
            )

        except Exception as exc:
            self._memory_error(
                "HEAP",
                "read",
                exc
            )

    def heap_free(self):
        if self.heap is None:
            self._memory_show(
                "HEAP",
                {"error": "HeapLab bulunamadÄ±."}
            )
            return

        try:
            address = self._heap_get_address()

            result = self._call(
                self.heap,
                "free",
                address
            )

            output = {
                "operation": "FREE",
                "address": hex(address),
                "result": result
            }

            self._memory_show(
                "HEAP FREE",
                output
            )

            self._log_live(
                "HEAP",
                "HEAP_FREE_COMPLETED",
                output
            )

        except Exception as exc:
            self._memory_error(
                "HEAP",
                "free",
                exc
            )

    def heap_status(self):
        if self.heap is None:
            self._memory_show(
                "HEAP",
                {"error": "HeapLab bulunamadÄ±."}
            )
            return

        try:
            result = self._call(
                self.heap,
                "status"
            )

            self._memory_show(
                "HEAP STATUS",
                result
            )

            self._log_live(
                "HEAP",
                "HEAP_STATUS_READ",
                result
            )

        except Exception as exc:
            self._memory_error(
                "HEAP",
                "status",
                exc
            )

    # =====================================================
    # PIPELINE TAB
    # =====================================================

    def _build_pipeline_tab(self):
        page = QWidget()
        layout = QVBoxLayout(page)

        title = QLabel(
            "FETCH â†’ DECODE â†’ EXECUTE â†’ MEMORY â†’ WRITEBACK"
        )
        title.setStyleSheet(
            f"font-size:15px;font-weight:bold;color:{CYAN};"
        )
        layout.addWidget(title)

        self.pipeline_program = QPlainTextEdit()
        self.pipeline_program.setPlaceholderText(
            "MOV RAX, 10\n"
            "MOV RBX, 20\n"
            "ADD RAX, RBX\n"
            "HLT"
        )

        layout.addWidget(self.pipeline_program)

        run_button = QPushButton("RUN PIPELINE")
        run_button.clicked.connect(self.run_pipeline)

        layout.addWidget(run_button)

        self.pipeline_output = QPlainTextEdit()
        self.pipeline_output.setReadOnly(True)

        layout.addWidget(self.pipeline_output)

        self.tabs.addTab(page, "PIPELINE")

    def run_pipeline(self):
        if self.pipeline is None:
            self.pipeline_output.setPlainText(
                "PipelineLab kullanÄ±lamÄ±yor."
            )

            self._log_live(
                "PIPELINE",
                "PIPELINE_MODULE_UNAVAILABLE",
                {},
                "WARNING"
            )
            return

        program = [
            line.strip()
            for line in self.pipeline_program.toPlainText().splitlines()
            if line.strip()
        ]

        if not program:
            self.pipeline_output.setPlainText(
                "Ã–nce bir Assembly programÄ± girin."
            )

            self._log_live(
                "PIPELINE",
                "PIPELINE_EXECUTION_REJECTED",
                {"reason": "Program boÅŸ."},
                "WARNING"
            )
            return

        self._log_live(
            "PIPELINE",
            "PIPELINE_GUI_EXECUTION_STARTED",
            {"program": program}
        )

        try:
            result = self._controller_call(
                "execute_pipeline",
                program
            )

            self.pipeline_output.setPlainText(
                self._format(result)
            )

            self._log_live(
                "PIPELINE",
                "PIPELINE_GUI_EXECUTED",
                {
                    "program": program,
                    "cpu_execution_linked": result.get(
                        "cpu_execution_linked"
                    ),
                    "cpu_execution": result.get(
                        "cpu_execution"
                    ),
                    "result": result
                }
            )

            self._refresh_cpu()

            self.visualizer_result = result
            self.visualizer_instructions = program
            self.visualizer_total_cycles = len(program) + 4
            self.visualizer_cycle = (
                1 if self.visualizer_total_cycles else 0
            )

            self._render_visualizer_timeline()
            self._render_visualizer_metrics(result)

            self.visualizer_next_button.setEnabled(
                self.visualizer_total_cycles > 1
            )

        except Exception as exc:
            self._log_live(
                "PIPELINE",
                "PIPELINE_GUI_EXECUTION_FAILED",
                {
                    "program": program,
                    "error": f"{type(exc).__name__}: {exc}"
                },
                "WARNING"
            )

            self.pipeline_output.setPlainText(
                f"PIPELINE ERROR\n\n"
                f"{type(exc).__name__}: {exc}"
            )

    # =====================================================
    # CPU VISUALIZER
    # =====================================================

    def _build_cpu_visualizer_tab(self):
        """BeÅŸ aÅŸamalÄ± CPU pipeline eÄŸitim gÃ¶rselleÅŸtiricisi."""
        page = QWidget()
        layout = QVBoxLayout(page)

        title = QLabel(
            "CPU DATAPATH | FIVE-STAGE PIPELINE VISUALIZER"
        )
        title.setStyleSheet(
            f"font-size:16px;font-weight:bold;color:{CYAN};"
        )
        layout.addWidget(title)

        description = QLabel(
            "ProgramÄ± merkezi CPU/Pipeline denetleyicisinde Ã§alÄ±ÅŸtÄ±rÄ±r. "
            "IF â†’ ID â†’ EX â†’ MEM â†’ WB Ã§izelgesi eÄŸitim amaÃ§lÄ± ideal akÄ±ÅŸÄ±; "
            "Ã§evrim, stall, hazard ve forwarding deÄŸerleri gerÃ§ek backend "
            "sonucunu gÃ¶sterir."
        )
        description.setWordWrap(True)
        description.setStyleSheet(f"color:{MUTED};")
        layout.addWidget(description)

        self.visualizer_program = QPlainTextEdit()
        self.visualizer_program.setPlaceholderText(
            "MOV RAX, 10\n"
            "MOV RBX, 20\n"
            "ADD RAX, RBX\n"
            "HLT"
        )
        self.visualizer_program.setPlainText(
            "MOV RAX, 10\n"
            "MOV RBX, 20\n"
            "ADD RAX, RBX\n"
            "HLT"
        )
        self.visualizer_program.setMaximumHeight(115)

        layout.addWidget(self.visualizer_program)

        controls = QHBoxLayout()

        run_button = QPushButton(
            "EXECUTE CPU + PIPELINE"
        )
        run_button.clicked.connect(
            self.run_cpu_visualizer
        )
        controls.addWidget(run_button)

        self.visualizer_next_button = QPushButton(
            "NEXT CYCLE"
        )
        self.visualizer_next_button.clicked.connect(
            self.visualizer_next_cycle
        )
        self.visualizer_next_button.setEnabled(False)

        controls.addWidget(self.visualizer_next_button)

        reset_button = QPushButton("RESET VIEW")
        reset_button.clicked.connect(
            self.visualizer_reset
        )
        controls.addWidget(reset_button)

        layout.addLayout(controls)

        self.visualizer_cycle_label = QLabel(
            "CYCLE: -- / --"
        )
        self.visualizer_cycle_label.setStyleSheet(
            f"color:{CYAN};font-weight:bold;font-size:13px;"
        )
        layout.addWidget(self.visualizer_cycle_label)

        self.visualizer_table = QTableWidget()
        self.visualizer_table.setColumnCount(0)
        self.visualizer_table.setRowCount(0)
        self.visualizer_table.setAlternatingRowColors(True)

        self.visualizer_table.setEditTriggers(
            QTableWidget.EditTrigger.NoEditTriggers
        )

        self.visualizer_table.horizontalHeader().setSectionResizeMode(
            QHeaderView.ResizeMode.ResizeToContents
        )

        self.visualizer_table.verticalHeader().setSectionResizeMode(
            QHeaderView.ResizeMode.ResizeToContents
        )

        layout.addWidget(self.visualizer_table, 3)

        self.visualizer_metrics = QPlainTextEdit()
        self.visualizer_metrics.setReadOnly(True)
        self.visualizer_metrics.setMaximumHeight(145)
        self.visualizer_metrics.setPlaceholderText(
            "GerÃ§ek CPU/Pipeline yÃ¼rÃ¼tme metrikleri burada gÃ¶sterilir."
        )

        layout.addWidget(self.visualizer_metrics)

        self.visualizer_instructions = []
        self.visualizer_cycle = 0
        self.visualizer_total_cycles = 0
        self.visualizer_result = None

        self.tabs.addTab(
            page,
            "CPU VISUALIZER"
        )

    def run_cpu_visualizer(self):
        if self.pipeline is None or self.cpu is None:
            message = (
                "CPU veya Pipeline modÃ¼lÃ¼ kullanÄ±lamÄ±yor."
            )

            self.visualizer_metrics.setPlainText(message)

            self._log_live(
                "CPU_VISUALIZER",
                "CPU_VISUALIZER_MODULE_UNAVAILABLE",
                {
                    "cpu_available": self.cpu is not None,
                    "pipeline_available": self.pipeline is not None
                },
                "WARNING"
            )
            return

        program = [
            line.strip()
            for line in self.visualizer_program.toPlainText().splitlines()
            if line.strip()
        ]

        if not program:
            self.visualizer_metrics.setPlainText(
                "Ã–nce Ã§alÄ±ÅŸtÄ±rÄ±lacak bir Assembly programÄ± girin."
            )
            return

        self._log_live(
            "CPU_VISUALIZER",
            "CPU_VISUALIZER_EXECUTION_STARTED",
            {
                "instruction_count": len(program),
                "program": program
            }
        )

        try:
            result = self._controller_call(
                "execute_pipeline",
                program
            )

            if not isinstance(result, dict):
                raise TypeError(
                    "execute_pipeline() sÃ¶zlÃ¼k (dict) sonuÃ§ dÃ¶ndÃ¼rmedi."
                )

            self.visualizer_result = result
            self.visualizer_instructions = program
            self.visualizer_total_cycles = len(program) + 4
            self.visualizer_cycle = (
                1 if self.visualizer_total_cycles else 0
            )

            self._render_visualizer_timeline()
            self._render_visualizer_metrics(result)

            self.visualizer_next_button.setEnabled(
                self.visualizer_total_cycles > 1
            )

            self._refresh_cpu()

            self._log_live(
                "CPU_VISUALIZER",
                "CPU_VISUALIZER_EXECUTION_COMPLETED",
                {
                    "instruction_count": len(program),
                    "timeline_cycles": self.visualizer_total_cycles,
                    "backend_cycles": result.get("cycles"),
                    "stalls": result.get("stalls"),
                    "hazards": result.get("hazards"),
                    "forwarding": result.get("forwarding"),
                    "cpu_execution_linked": result.get(
                        "cpu_execution_linked"
                    )
                }
            )

        except Exception as exc:
            message = (
                f"CPU VISUALIZER ERROR\n\n"
                f"{type(exc).__name__}: {exc}"
            )

            self.visualizer_metrics.setPlainText(message)

            self._log_live(
                "CPU_VISUALIZER",
                "CPU_VISUALIZER_EXECUTION_FAILED",
                {
                    "program": program,
                    "error": f"{type(exc).__name__}: {exc}"
                },
                "WARNING"
            )

    def _render_visualizer_timeline(self):
        stages = [
            "IF",
            "ID",
            "EX",
            "MEM",
            "WB"
        ]

        instructions = self.visualizer_instructions
        total_cycles = self.visualizer_total_cycles

        self.visualizer_table.clear()
        self.visualizer_table.setRowCount(
            len(instructions)
        )
        self.visualizer_table.setColumnCount(
            total_cycles + 1
        )

        headers = (
                ["INSTRUCTION"]
                + [
                    f"CYCLE {cycle}"
                    for cycle in range(1, total_cycles + 1)
                ]
        )

        self.visualizer_table.setHorizontalHeaderLabels(
            headers
        )

        for row, instruction in enumerate(instructions):
            self.visualizer_table.setItem(
                row,
                0,
                QTableWidgetItem(instruction)
            )

            for cycle in range(1, total_cycles + 1):
                stage_index = cycle - row - 1

                value = (
                    stages[stage_index]
                    if 0 <= stage_index < len(stages)
                    else ""
                )

                item = QTableWidgetItem(value)
                item.setTextAlignment(0x84)

                self.visualizer_table.setItem(
                    row,
                    cycle,
                    item
                )

        self._highlight_visualizer_cycle()

    def _highlight_visualizer_cycle(self):
        if self.visualizer_total_cycles <= 0:
            self.visualizer_cycle_label.setText(
                "CYCLE: -- / --"
            )
            return

        self.visualizer_cycle = max(
            1,
            min(
                self.visualizer_cycle,
                self.visualizer_total_cycles
            )
        )

        self.visualizer_cycle_label.setText(
            f"CYCLE: {self.visualizer_cycle} / "
            f"{self.visualizer_total_cycles} "
            "| IDEALIZED FIVE-STAGE VIEW"
        )

        for row in range(
                self.visualizer_table.rowCount()
        ):
            for column in range(
                    1,
                    self.visualizer_table.columnCount()
            ):
                item = self.visualizer_table.item(
                    row,
                    column
                )

                if item is None:
                    continue

                if column == self.visualizer_cycle:
                    item.setBackground(
                        QColor("#1d4ed8")
                    )
                    item.setForeground(
                        QColor("#ffffff")
                    )
                else:
                    item.setBackground(
                        QColor("#0b1424")
                    )
                    item.setForeground(
                        QColor(TEXT)
                    )

        self.visualizer_next_button.setEnabled(
            self.visualizer_cycle
            < self.visualizer_total_cycles
        )

    def visualizer_next_cycle(self):
        if (
                self.visualizer_cycle
                < self.visualizer_total_cycles
        ):
            self.visualizer_cycle += 1

            self._highlight_visualizer_cycle()

            self._log_live(
                "CPU_VISUALIZER",
                "CPU_VISUALIZER_CYCLE_ADVANCED",
                {
                    "cycle": self.visualizer_cycle,
                    "total_cycles": self.visualizer_total_cycles
                }
            )

    def visualizer_reset(self):
        self.visualizer_cycle = (
            1 if self.visualizer_total_cycles else 0
        )

        self._highlight_visualizer_cycle()

        if self.visualizer_total_cycles:
            self._log_live(
                "CPU_VISUALIZER",
                "CPU_VISUALIZER_VIEW_RESET",
                {
                    "cycle": self.visualizer_cycle
                }
            )

    def _render_visualizer_metrics(self, result):
        preferred = [
            "success",
            "cpu_execution_linked",
            "cycles",
            "cpi",
            "fetched",
            "completed",
            "stalls",
            "hazards",
            "forwarding",
            "mispredictions",
            "flushes"
        ]

        metrics = {
            key: result[key]
            for key in preferred
            if key in result
        }

        metrics["timeline_note"] = (
            "The IF/ID/EX/MEM/WB grid is an idealized teaching schedule. "
            "Metrics above are returned by the actual AEGIS pipeline backend."
        )

        metrics["backend_result"] = result

        self.visualizer_metrics.setPlainText(
            self._format(metrics)
        )

    # =====================================================
    # BUS TAB
    # =====================================================

    def _build_bus_tab(self):
        page = QWidget()
        layout = QVBoxLayout(page)

        title = QLabel("SYSTEM BUS ARCHITECTURE")
        title.setStyleSheet(
            f"font-size:16px;font-weight:bold;color:{CYAN};"
        )
        layout.addWidget(title)

        self.bus_table = QTableWidget()
        self.bus_table.setColumnCount(2)
        self.bus_table.setHorizontalHeaderLabels(
            ["BUS TYPE", "FUNCTION"]
        )

        self.bus_table.horizontalHeader().setSectionResizeMode(
            QHeaderView.ResizeMode.Stretch
        )

        rows = [
            (
                "DATA BUS",
                "Transfers data between components"
            ),
            (
                "ADDRESS BUS",
                "Selects memory and I/O addresses"
            ),
            (
                "CONTROL BUS",
                "Carries control and timing signals"
            ),
        ]

        self.bus_table.setRowCount(len(rows))

        for row, values in enumerate(rows):
            for col, value in enumerate(values):
                self.bus_table.setItem(
                    row,
                    col,
                    QTableWidgetItem(value)
                )

        layout.addWidget(self.bus_table)

        controls = QGroupBox("BUS TRANSACTION")
        form = QGridLayout(controls)

        self.bus_source = QLineEdit("CPU")
        self.bus_destination = QLineEdit("RAM")
        self.bus_address = QLineEdit("0")

        self.bus_operation = QComboBox()
        self.bus_operation.addItems([
            "READ",
            "WRITE",
            "IO_READ",
            "IO_WRITE"
        ])

        self.bus_data = QLineEdit("0")

        form.addWidget(QLabel("SOURCE"), 0, 0)
        form.addWidget(self.bus_source, 0, 1)

        form.addWidget(QLabel("DESTINATION"), 1, 0)
        form.addWidget(self.bus_destination, 1, 1)

        form.addWidget(QLabel("ADDRESS"), 2, 0)
        form.addWidget(self.bus_address, 2, 1)

        form.addWidget(QLabel("OPERATION"), 3, 0)
        form.addWidget(self.bus_operation, 3, 1)

        form.addWidget(QLabel("DATA"), 4, 0)
        form.addWidget(self.bus_data, 4, 1)

        execute = QPushButton("TRANSFER BUS DATA")
        execute.clicked.connect(
            self.execute_bus_transfer
        )

        form.addWidget(execute, 5, 0, 1, 2)

        layout.addWidget(controls)

        self.bus_output = QPlainTextEdit()
        self.bus_output.setReadOnly(True)

        layout.addWidget(self.bus_output)

        self.tabs.addTab(
            page,
            "SYSTEM BUS"
        )

    def execute_bus_transfer(self):
        if self.bus is None:
            self.bus_output.setPlainText(
                "BusModel kullanÄ±lamÄ±yor."
            )

            self._log_live(
                "BUS",
                "BUS_MODULE_UNAVAILABLE",
                {},
                "WARNING"
            )
            return

        try:
            source = self.bus_source.text().strip()
            destination = self.bus_destination.text().strip()

            address = int(
                self.bus_address.text().strip(),
                0
            )

            operation = self.bus_operation.currentText()

            data = self._parse_operand(
                self.bus_data.text()
            )

            if not source or not destination:
                raise ValueError(
                    "Source ve destination boÅŸ olamaz."
                )

            transaction = {
                "source": source,
                "destination": destination,
                "address": hex(address),
                "operation": operation,
                "data": data
            }

            self._log_live(
                "BUS",
                "BUS_TRANSACTION_STARTED",
                transaction
            )

            result = self._call(
                self.bus,
                "transfer",
                source,
                destination,
                address,
                operation,
                data
            )

            output = {
                **transaction,
                "result": result
            }

            self.bus_output.setPlainText(
                self._format(output)
            )

            self._log_live(
                "BUS",
                "BUS_TRANSACTION_COMPLETED",
                output
            )

        except Exception as exc:
            self._log_live(
                "BUS",
                "BUS_TRANSACTION_FAILED",
                {
                    "source": self.bus_source.text(),
                    "destination": self.bus_destination.text(),
                    "address": self.bus_address.text(),
                    "operation": self.bus_operation.currentText(),
                    "data": self.bus_data.text(),
                    "error": f"{type(exc).__name__}: {exc}"
                },
                "WARNING"
            )

            self.bus_output.setPlainText(
                f"BUS ERROR\n\n"
                f"{type(exc).__name__}: {exc}"
            )

    # =====================================================
    # REFRESH CPU
    # =====================================================

    def _refresh_cpu(self):
        if self.cpu is None:
            self.cpu_output.setPlainText(
                "CPU component unavailable."
            )
            return

        registers = getattr(
            self.cpu,
            "registers",
            {}
        )

        flags = getattr(
            self.cpu,
            "flags",
            {}
        )

        if not isinstance(registers, dict):
            registers = {}

        if not isinstance(flags, dict):
            flags = {}

        # StackLab ve CPULab aynÄ± stack nesnesini kullanÄ±yorsa
        # RSP/RBP deÄŸerlerini gÃ¼ncel StackLab durumundan oku.
        if self.stack is not None:
            stack_pointer = getattr(
                self.stack,
                "sp",
                None
            )

            if stack_pointer is None:
                stack_pointer = getattr(
                    self.stack,
                    "rsp",
                    None
                )

            base_pointer = getattr(
                self.stack,
                "bp",
                None
            )

            if base_pointer is None:
                base_pointer = getattr(
                    self.stack,
                    "rbp",
                    None
                )

            if stack_pointer is not None and "RSP" in registers:
                registers["RSP"] = stack_pointer

            if base_pointer is not None and "RBP" in registers:
                registers["RBP"] = base_pointer

        self.register_table.setRowCount(
            len(registers)
        )

        for row, (name, value) in enumerate(
                registers.items()
        ):
            self.register_table.setItem(
                row,
                0,
                QTableWidgetItem(str(name))
            )

            self.register_table.setItem(
                row,
                1,
                QTableWidgetItem(str(value))
            )

        for name, label in self.flag_values.items():
            value = flags.get(name, 0)

            label.setText(str(value))

            label.setStyleSheet(
                f"color:{GREEN if value else MUTED};"
                "font-weight:bold;"
            )

        details = {
            "program_counter": getattr(
                self.cpu,
                "pc",
                None
            ),
            "instruction_count": getattr(
                self.cpu,
                "instruction_count",
                None
            ),
            "halted": getattr(
                self.cpu,
                "halted",
                None
            ),
        }

        self.cpu_output.setPlainText(
            self._format(details)
        )

    # =====================================================
    # REFRESH ALL
    # =====================================================

    def _refresh_all(self):
        components = {
            "cpu": self.cpu,
            "memory": self.memory,
            "digital_logic": self.logic,
            "pipeline": self.pipeline,
            "bus": self.bus,
        }

        available = 0

        for name, component in components.items():
            ready = component is not None

            if ready:
                available += 1

            label = self.overview_values[name]

            label.setText(
                "ONLINE" if ready else "OFFLINE"
            )

            label.setStyleSheet(
                f"color:{GREEN if ready else RED};"
                "font-size:19px;font-weight:900;"
            )

        self.system_label.setText(
            f"{available}/{len(components)} MODULES ONLINE"
        )

        self.system_label.setStyleSheet(
            f"color:{GREEN if available == len(components) else ORANGE};"
            "font-weight:bold;"
        )

        self._refresh_cpu()

        try:
            status = {}

            if self.controller is not None:
                method = getattr(
                    self.controller,
                    "system_status",
                    None
                )

                if callable(method):
                    status = method()

            self.overview_output.setPlainText(
                self._format(status)
            )

        except Exception as exc:
            self.overview_output.setPlainText(
                str(exc)
            )

        try:
            if self.pipeline is not None:
                status = self._call(
                    self.pipeline,
                    "status"
                )

                self.pipeline_output.setPlaceholderText(
                    self._format(status)
                )

        except Exception:
            pass

        try:
            if self.bus is not None:
                status_method = getattr(
                    self.bus,
                    "status",
                    None
                )

                if callable(status_method):
                    status = status_method()

                    self.bus_output.setPlainText(
                        self._format(status)
                    )

        except Exception as exc:
            self.bus_output.setPlainText(
                str(exc)
            )

    # =====================================================
    # CLOSE
    # =====================================================

    def closeEvent(self, event):
        if hasattr(self, "refresh_timer"):
            self.refresh_timer.stop()

        self._log_live(
            "ARCHITECTURE",
            "ARCHITECTURE_WINDOW_CLOSED",
            {}
        )

        event.accept()
