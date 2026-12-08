from PySide6.QtWidgets import (
    QDialog, QVBoxLayout, QHBoxLayout, QGridLayout,
    QLabel, QPushButton, QComboBox, QSpinBox,
    QCheckBox, QTableWidget, QTableWidgetItem, QGroupBox
)
from PySide6.QtCore import Qt

from core.digital_logic_lab import DigitalLogicLab
from core.aegis_controller import controller


class DigitalLogicWindow(QDialog):

    def __init__(self, parent=None):
        super().__init__(parent)

        self.setWindowTitle("AEGIS AI | Digital Logic Laboratory")
        self.resize(950, 700)

        self.lab = DigitalLogicLab()

        self.logger = getattr(controller, "logger", None)

        self._updating_circuit = False

        self.setStyleSheet("""
            QDialog, QWidget {
                background: #080e1b;
                color: #e2e8f0;
                font-family: Segoe UI;
            }
            QGroupBox {
                border: 1px solid #334155;
                border-radius: 8px;
                margin-top: 12px;
                padding: 12px;
                font-weight: bold;
                color: #38bdf8;
            }
            QGroupBox::title {
                subcontrol-origin: margin;
                left: 10px;
                padding: 0 5px;
            }
            QPushButton {
                background: #1d4ed8;
                color: white;
                padding: 9px;
                border-radius: 5px;
                font-weight: bold;
            }
            QPushButton:hover {
                background: #2563eb;
            }
            QComboBox, QSpinBox {
                background: #111c2e;
                color: #e2e8f0;
                border: 1px solid #334155;
                padding: 6px;
                border-radius: 4px;
            }
            QCheckBox {
                color: #e2e8f0;
                spacing: 7px;
            }
            QTableWidget {
                background: #0b1424;
                color: #e2e8f0;
                gridline-color: #334155;
                alternate-background-color: #111c2e;
            }
            QHeaderView::section {
                background: #17243a;
                color: #38bdf8;
                padding: 7px;
                border: none;
            }
        """)

        root = QVBoxLayout(self)

        title = QLabel("DIGITAL LOGIC DESIGN LAB")
        title.setStyleSheet(
            "font-size:23px;font-weight:900;color:#38bdf8;"
        )
        root.addWidget(title)

        subtitle = QLabel(
            "Interactive Logic Gates | MUX | Decoder | Encoder"
        )
        subtitle.setStyleSheet("color:#94a3b8;")
        root.addWidget(subtitle)

        # =====================================================
        # CIRCUIT SELECTOR
        # =====================================================

        circuit_group = QGroupBox("CIRCUIT SELECTOR")
        circuit_layout = QHBoxLayout(circuit_group)

        self.circuit = QComboBox()
        self.circuit.addItems([
            "AND GATE",
            "OR GATE",
            "XOR GATE",
            "NOT GATE",
            "MUX 4:1",
            "DECODER 2:4",
            "DECODER 3:8",
            "ENCODER 4:2",
            "PRIORITY ENCODER 4:2",
        ])

        self.circuit.currentTextChanged.connect(
            self.update_circuit
        )

        circuit_layout.addWidget(QLabel("Circuit:"))
        circuit_layout.addWidget(self.circuit, 1)

        root.addWidget(circuit_group)

        # =====================================================
        # INPUT CONTROLS
        # =====================================================

        input_group = QGroupBox("INPUT CONTROLS")
        input_layout = QGridLayout(input_group)

        self.inputs = []

        for i in range(4):
            checkbox = QCheckBox(f"I{i}")
            checkbox.stateChanged.connect(self.calculate)

            self.inputs.append(checkbox)
            input_layout.addWidget(checkbox, 0, i)

        input_layout.addWidget(QLabel("A:"), 1, 0)

        self.a = QSpinBox()
        self.a.setRange(0, 1)
        self.a.valueChanged.connect(self.calculate)

        input_layout.addWidget(self.a, 1, 1)

        input_layout.addWidget(QLabel("B:"), 1, 2)

        self.b = QSpinBox()
        self.b.setRange(0, 1)
        self.b.valueChanged.connect(self.calculate)

        input_layout.addWidget(self.b, 1, 3)

        input_layout.addWidget(QLabel("SELECT:"), 2, 0)

        self.select = QSpinBox()
        self.select.setRange(0, 3)
        self.select.valueChanged.connect(self.calculate)

        input_layout.addWidget(self.select, 2, 1)

        input_layout.addWidget(QLabel("BINARY INPUT:"), 2, 2)

        self.binary = QSpinBox()
        self.binary.setRange(0, 7)
        self.binary.valueChanged.connect(self.calculate)

        input_layout.addWidget(self.binary, 2, 3)

        root.addWidget(input_group)

        # =====================================================
        # LIVE OUTPUT
        # =====================================================

        output_group = QGroupBox("LIVE CIRCUIT OUTPUT")
        output_layout = QVBoxLayout(output_group)

        self.output = QLabel("Y = 0")
        self.output.setAlignment(
            Qt.AlignmentFlag.AlignCenter
        )
        self.output.setMinimumHeight(90)

        self.output.setStyleSheet("""
            background: #0f2740;
            color: #22c55e;
            font-size: 30px;
            font-weight: 900;
            border: 1px solid #2563eb;
            border-radius: 8px;
        """)

        self.explanation = QLabel("Select a circuit.")
        self.explanation.setAlignment(
            Qt.AlignmentFlag.AlignCenter
        )
        self.explanation.setStyleSheet(
            "color:#94a3b8;"
        )

        output_layout.addWidget(self.output)
        output_layout.addWidget(self.explanation)

        root.addWidget(output_group)

        # =====================================================
        # TRUTH TABLE
        # =====================================================

        table_group = QGroupBox("TRUTH TABLE")
        table_layout = QVBoxLayout(table_group)

        self.table = QTableWidget()
        self.table.setAlternatingRowColors(True)

        self.table.setEditTriggers(
            QTableWidget.EditTrigger.NoEditTriggers
        )

        self.table.horizontalHeader().setStretchLastSection(True)

        table_layout.addWidget(self.table)
        root.addWidget(table_group, 1)

        # =====================================================
        # BUTTONS
        # =====================================================

        buttons = QHBoxLayout()

        reset = QPushButton("RESET INPUTS")
        reset.clicked.connect(self.reset_inputs)

        close = QPushButton("CLOSE LAB")
        close.clicked.connect(self.close)

        buttons.addWidget(reset)
        buttons.addStretch()
        buttons.addWidget(close)

        root.addLayout(buttons)

        # INITIALIZATION

        self.update_circuit()

        self._log_live(
            "DIGITAL_LOGIC_WINDOW_INITIALIZED",
            {
                "module": "DIGITAL_LOGIC",
                "available_circuits": self.circuit.count()
            }
        )

    # =========================================================
    # CENTRAL LIVE LOGGER
    # =========================================================

    def _log_live(
        self,
        event,
        details=None,
        severity="NORMAL"
    ):

        details = details or {}

        payload = {
            "source": "LAB",
            "module": "DIGITAL_LOGIC",
            "details": details
        }

        if self.logger is None:
            print(
                f"[AEGIS LAB] [{severity}] "
                f"[DIGITAL_LOGIC] {event} | {details}",
                flush=True
            )
            return

        try:
            self.logger.log_event(
                event_type=event,
                severity=severity,
                details=payload
            )

        except Exception as error:
            print(
                f"[AEGIS LIVE LOG ERROR] {error}",
                flush=True
            )

    # =========================================================
    # INPUT SNAPSHOT
    # =========================================================

    def get_input_state(self):

        return {
            "circuit": self.circuit.currentText(),
            "A": self.a.value(),
            "B": self.b.value(),
            "inputs": [
                int(item.isChecked())
                for item in self.inputs
            ],
            "select": self.select.value(),
            "binary_input": self.binary.value()
        }

    # =========================================================
    # CIRCUIT SELECTION
    # =========================================================

    def update_circuit(self, *_):

        name = self.circuit.currentText()

        is_gate = name in (
            "AND GATE",
            "OR GATE",
            "XOR GATE",
            "NOT GATE"
        )

        self._updating_circuit = True

        try:
            for widget in (self.a, self.b):
                widget.setVisible(is_gate)

            for checkbox in self.inputs:
                checkbox.setVisible(
                    name in (
                        "MUX 4:1",
                        "ENCODER 4:2",
                        "PRIORITY ENCODER 4:2"
                    )
                )

            self.select.setVisible(
                name == "MUX 4:1"
            )

            self.binary.setVisible(
                name in (
                    "DECODER 2:4",
                    "DECODER 3:8"
                )
            )

        finally:
            self._updating_circuit = False

        self.calculate()
        self.build_truth_table()

        self._log_live(
            "DIGITAL_CIRCUIT_SELECTED",
            {
                "circuit": name,
                "inputs": self.get_input_state()
            }
        )

    # =========================================================
    # CIRCUIT CALCULATION
    # =========================================================

    def calculate(self, *_):

        if self._updating_circuit:
            return

        name = self.circuit.currentText()

        a = self.a.value()
        b = self.b.value()

        bits = [
            int(item.isChecked())
            for item in self.inputs
        ]

        try:

            if name == "AND GATE":
                result = a & b

            elif name == "OR GATE":
                result = a | b

            elif name == "XOR GATE":
                result = a ^ b

            elif name == "NOT GATE":
                result = 1 - a

            elif name == "MUX 4:1":
                result = self.lab.mux(
                    bits,
                    self.select.value()
                )

            elif name == "DECODER 2:4":
                result = self.lab.decoder_2_to_4(
                    self.binary.value() % 4
                )

            elif name == "DECODER 3:8":
                result = self.lab.decoder_3_to_8(
                    self.binary.value()
                )

            elif name == "ENCODER 4:2":
                result = self.lab.encoder_4_to_2(bits)

            elif name == "PRIORITY ENCODER 4:2":
                result = self.lab.priority_encoder_4_to_2(bits)

            else:
                raise ValueError(
                    f"Unsupported circuit: {name}"
                )

            self.output.setText(
                f"Y = {result}"
            )

            self.explanation.setText(
                f"{name} | Calculation successful"
            )

            self._log_live(
                "DIGITAL_CIRCUIT_CALCULATED",
                {
                    "circuit": name,
                    "inputs": self.get_input_state(),
                    "result": result
                }
            )

        except Exception as error:

            self.output.setText("INVALID INPUT")

            self.explanation.setText(
                str(error)
            )

            self._log_live(
                "DIGITAL_CIRCUIT_CALCULATION_FAILED",
                {
                    "circuit": name,
                    "inputs": self.get_input_state(),
                    "error": str(error)
                },
                severity="WARNING"
            )

    # =========================================================
    # TRUTH TABLE GENERATOR
    # =========================================================

    def build_truth_table(self):

        name = self.circuit.currentText()

        if name in (
            "AND GATE",
            "OR GATE",
            "XOR GATE"
        ):

            headers = ["A", "B", "Y"]
            rows = []

            for a in (0, 1):
                for b in (0, 1):

                    if name == "AND GATE":
                        y = a & b

                    elif name == "OR GATE":
                        y = a | b

                    else:
                        y = a ^ b

                    rows.append([a, b, y])

        elif name == "NOT GATE":

            headers = ["A", "Y"]

            rows = [
                [a, 1 - a]
                for a in (0, 1)
            ]

        elif name == "MUX 4:1":

            headers = [
                "S1", "S0",
                "I0", "I1", "I2", "I3",
                "Y"
            ]

            rows = []

            for s in range(4):
                for value in range(16):

                    bits = [
                        (value >> i) & 1
                        for i in range(4)
                    ]

                    rows.append([
                        (s >> 1) & 1,
                        s & 1,
                        *bits,
                        bits[s]
                    ])

        elif name == "DECODER 2:4":

            headers = [
                "A1", "A0",
                "Y0", "Y1", "Y2", "Y3"
            ]

            rows = []

            for value in range(4):

                out = self.lab.decoder_2_to_4(value)

                rows.append([
                    (value >> 1) & 1,
                    value & 1,
                    *out
                ])

        elif name == "DECODER 3:8":

            headers = (
                ["A2", "A1", "A0"]
                + [f"Y{i}" for i in range(8)]
            )

            rows = []

            for value in range(8):

                out = self.lab.decoder_3_to_8(value)

                rows.append([
                    (value >> 2) & 1,
                    (value >> 1) & 1,
                    value & 1,
                    *out
                ])

        elif name == "ENCODER 4:2":

            headers = [
                "I0", "I1", "I2", "I3",
                "Y1", "Y0"
            ]

            rows = []

            for i in range(4):

                bits = [
                    int(j == i)
                    for j in range(4)
                ]

                out = self.lab.encoder_4_to_2(bits)

                rows.append([
                    *bits,
                    *out
                ])

        else:

            headers = [
                "I0", "I1", "I2", "I3",
                "VALID", "Y1", "Y0", "PRIORITY"
            ]

            rows = []

            for value in range(16):

                bits = [
                    (value >> i) & 1
                    for i in range(4)
                ]

                result = self.lab.priority_encoder_4_to_2(
                    bits
                )

                rows.append([
                    *bits,
                    result["valid"],
                    *result["output"],
                    (
                        result["priority_input"]
                        if result["priority_input"] is not None
                        else "-"
                    )
                ])

        self.table.setColumnCount(len(headers))
        self.table.setRowCount(len(rows))

        self.table.setHorizontalHeaderLabels(headers)

        for r, row in enumerate(rows):

            for c, value in enumerate(row):

                item = QTableWidgetItem(str(value))

                item.setTextAlignment(
                    Qt.AlignmentFlag.AlignCenter
                )

                self.table.setItem(r, c, item)

        self.table.resizeColumnsToContents()

    # =========================================================
    # RESET
    # =========================================================

    def reset_inputs(self):

        for checkbox in self.inputs:
            checkbox.setChecked(False)

        self.a.setValue(0)
        self.b.setValue(0)
        self.select.setValue(0)
        self.binary.setValue(0)

        self.calculate()

        self._log_live(
            "DIGITAL_LOGIC_INPUTS_RESET",
            {
                "circuit": self.circuit.currentText(),
                "inputs": self.get_input_state()
            }
        )

    # =========================================================
    # CLOSE
    # =========================================================

    def closeEvent(self, event):

        self._log_live(
            "DIGITAL_LOGIC_WINDOW_CLOSED",
            {
                "last_circuit": self.circuit.currentText(),
                "last_inputs": self.get_input_state()
            }
        )

        event.accept()