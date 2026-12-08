
import json

from PySide6.QtWidgets import (
    QWidget, QVBoxLayout, QHBoxLayout, QLabel,
    QPushButton, QTextEdit, QGridLayout, QFrame,
    QTabWidget, QFormLayout, QLineEdit, QComboBox,
    QSpinBox, QGroupBox
)
from PySide6.QtCore import Qt

from core.aegis_controller import controller


class CentralControl(QWidget):

    def __init__(self):
        super().__init__()

        self.controller = controller
        self.logger = getattr(self.controller, "logger", None)

        self.setWindowTitle("AEGIS AI - Central Control")
        self.resize(1450, 950)

        self.setStyleSheet("""
            QWidget {
                background: #07111f;
                color: #e5f3ff;
                font-family: Segoe UI;
            }
            QFrame, QGroupBox {
                background: #0d1b2c;
                border: 1px solid #1c3852;
                border-radius: 10px;
            }
            QGroupBox {
                margin-top: 12px;
                padding: 12px;
                font-weight: bold;
                color: #32c5f4;
            }
            QGroupBox::title {
                subcontrol-origin: margin;
                left: 12px;
                padding: 0 5px;
            }
            QPushButton {
                background: #123b58;
                color: white;
                padding: 9px;
                border-radius: 7px;
                font-weight: bold;
            }
            QPushButton:hover {
                background: #17618a;
            }
            QLineEdit, QTextEdit, QComboBox, QSpinBox {
                background: #091522;
                color: #e5f3ff;
                border: 1px solid #1c3852;
                border-radius: 6px;
                padding: 7px;
            }
            QTabWidget::pane {
                border: 1px solid #1c3852;
                border-radius: 8px;
            }
            QTabBar::tab {
                background: #0d1b2c;
                color: #b9d9ef;
                padding: 10px 16px;
                margin: 2px;
                border-radius: 5px;
            }
            QTabBar::tab:selected {
                background: #17618a;
                color: white;
            }
        """)

        self._build_ui()
        self.refresh_status()

        self.tabs.currentChanged.connect(self._on_tab_changed)

        self._log_live(
            "CENTRAL_CONTROL_INITIALIZED",
            {
                "window": "CentralControl",
                "tabs": self.tabs.count()
            }
        )

    # ==================================================
    # CENTRAL LOGGER
    # ==================================================

    def _log_live(
        self,
        event,
        details=None,
        severity="NORMAL"
    ):

        payload = {
            "source": "LAB",
            "module": "CENTRAL_CONTROL",
            "details": details or {}
        }

        try:
            if self.logger:
                self.logger.log_event(
                    event_type=event,
                    severity=severity,
                    details=payload
                )
            else:
                print(
                    f"[CENTRAL CONTROL] {event} | {payload}",
                    flush=True
                )

        except Exception as exc:
            print(
                f"[CENTRAL CONTROL LOGGER ERROR] {exc}",
                flush=True
            )

    def _on_tab_changed(self, index):

        if 0 <= index < self.tabs.count():
            self._log_live(
                "CENTRAL_CONTROL_TAB_CHANGED",
                {
                    "tab": self.tabs.tabText(index),
                    "index": index
                }
            )

    # ==================================================
    # MAIN UI
    # ==================================================

    def _build_ui(self):

        main = QVBoxLayout(self)

        title = QLabel("AEGIS AI | CENTRAL CONTROL CENTER")
        title.setAlignment(Qt.AlignCenter)
        title.setStyleSheet(
            "font-size: 22px; font-weight: bold; padding: 12px;"
        )
        main.addWidget(title)

        self.status_grid = QGridLayout()
        self.status_grid.setSpacing(8)
        main.addLayout(self.status_grid)

        self.tabs = QTabWidget()
        main.addWidget(self.tabs, 3)

        self._build_cpu_tab()
        self._build_memory_tab()
        self._build_logic_tab()
        self._build_bus_tab()
        self._build_interrupt_tab()
        self._build_io_tab()
        self._build_gpu_tab()

        output_group = QGroupBox("EXECUTION OUTPUT / EVENT RESULTS")
        output_layout = QVBoxLayout(output_group)

        self.output = QTextEdit()
        self.output.setReadOnly(True)
        self.output.setMinimumHeight(180)
        output_layout.addWidget(self.output)

        main.addWidget(output_group, 2)

        buttons = QHBoxLayout()

        refresh = QPushButton("SYSTEM STATUS")
        refresh.clicked.connect(self.refresh_status)

        security = QPushButton("SECURITY STATUS")
        security.clicked.connect(
            lambda: self.run_lab("security")
        )

        buttons.addWidget(refresh)
        buttons.addWidget(security)

        main.addLayout(buttons)

    # ==================================================
    # HELPERS
    # ==================================================

    def _new_tab(self, name):
        tab = QWidget()
        layout = QVBoxLayout(tab)
        layout.setSpacing(12)
        self.tabs.addTab(tab, name)
        return layout

    def _group(self, layout, title):
        group = QGroupBox(title)
        form = QFormLayout(group)
        form.setSpacing(10)
        layout.addWidget(group)
        return form

    def _line(self, form, label, default=""):
        field = QLineEdit(str(default))
        form.addRow(label, field)
        return field

    def _combo(self, form, label, options):
        field = QComboBox()
        field.addItems(options)
        form.addRow(label, field)
        return field

    def _spin(
        self,
        form,
        label,
        minimum=0,
        maximum=1000000,
        default=0
    ):
        field = QSpinBox()
        field.setRange(minimum, maximum)
        field.setValue(default)
        form.addRow(label, field)
        return field

    def _button(self, layout, label, callback):
        button = QPushButton(label)
        button.clicked.connect(callback)
        layout.addWidget(button)
        return button

    def _integer(self, value):
        return int(str(value).strip(), 0)

    def _json_result(self, result):
        return json.dumps(
            result,
            indent=2,
            ensure_ascii=False,
            default=str
        )

    def _execute(self, title, callback, details=None):

        self._log_live(
            "CENTRAL_CONTROL_OPERATION_STARTED",
            {
                "operation": title,
                "parameters": details or {}
            }
        )

        try:
            result = callback()

            self.output.setPlainText(
                title + "\n\n" + self._json_result(result)
            )

            self._log_live(
                "CENTRAL_CONTROL_OPERATION_COMPLETED",
                {
                    "operation": title,
                    "parameters": details or {},
                    "result": result
                }
            )

            self.refresh_status(preserve_output=True)

            return result

        except Exception as exc:

            self.output.setPlainText(
                title + " FAILED\n\n"
                + type(exc).__name__ + ": " + str(exc)
            )

            self._log_live(
                "CENTRAL_CONTROL_OPERATION_FAILED",
                {
                    "operation": title,
                    "parameters": details or {},
                    "error_type": type(exc).__name__,
                    "error": str(exc)
                },
                severity="WARNING"
            )

            print(
                f"[CENTRAL CONTROL] {title} FAILED: {exc}",
                flush=True
            )

            return None

    # ==================================================
    # CPU / PIPELINE
    # ==================================================

    def _build_cpu_tab(self):

        layout = self._new_tab("CPU / PIPELINE")

        form = self._group(
            layout,
            "ASSEMBLY PROGRAM INPUT"
        )

        self.assembly_input = QTextEdit()
        self.assembly_input.setMinimumHeight(180)
        self.assembly_input.setPlaceholderText(
            "Assembly programunu buraya gir.\n"
            "Örnek:\n"
            "MOV RAX, 10\n"
            "MOV RBX, 20\n"
            "ADD RAX, RBX\n"
            "HLT"
        )

        form.addRow("ASSEMBLY CODE", self.assembly_input)

        self.max_steps = self._spin(
            form,
            "MAXIMUM STEPS",
            1,
            1000000,
            10000
        )

        buttons = QHBoxLayout()

        self._button(
            buttons,
            "EXECUTE ON CPU",
            self.execute_cpu
        )

        self._button(
            buttons,
            "EXECUTE CPU + PIPELINE",
            self.execute_pipeline
        )

        layout.addLayout(buttons)
        layout.addStretch()

    def execute_cpu(self):

        program = self.assembly_input.toPlainText().strip()

        if not program:
            self._execute(
                "CPU ASSEMBLY EXECUTION",
                lambda: (_ for _ in ()).throw(
                    ValueError("Assembly programu boş olamaz.")
                )
            )
            return

        self._execute(
            "CPU ASSEMBLY EXECUTION",
            lambda: self.controller.execute_assembly(
                program,
                max_steps=self.max_steps.value()
            ),
            {
                "max_steps": self.max_steps.value(),
                "program_length": len(program)
            }
        )

    def execute_pipeline(self):

        program = self.assembly_input.toPlainText().strip()

        if not program:
            self._execute(
                "CPU + PIPELINE EXECUTION",
                lambda: (_ for _ in ()).throw(
                    ValueError("Assembly programu boş olamaz.")
                )
            )
            return

        self._execute(
            "CPU + PIPELINE EXECUTION",
            lambda: self.controller.execute_pipeline(program),
            {
                "program_length": len(program)
            }
        )

    # ==================================================
    # MEMORY
    # ==================================================

    def _build_memory_tab(self):

        layout = self._new_tab("MEMORY")

        form = self._group(
            layout,
            "RAM / CACHE MEMORY ACCESS"
        )

        self.memory_address = self._line(
            form, "ADDRESS (decimal / hex)", "0x1000"
        )

        self.memory_value = self._line(
            form, "DATA VALUE", "123"
        )

        self.memory_size = self._combo(
            form, "ACCESS SIZE (bytes)",
            ["1", "2", "4", "8"]
        )

        buttons = QHBoxLayout()

        self._button(
            buttons, "READ MEMORY", self.memory_read
        )

        self._button(
            buttons, "WRITE MEMORY", self.memory_write
        )

        layout.addLayout(buttons)
        layout.addStretch()

    def memory_read(self):

        address = self._integer(self.memory_address.text())
        size = int(self.memory_size.currentText())

        self._execute(
            "MEMORY READ",
            lambda: self.controller.memory_read(address, size),
            {
                "address": hex(address),
                "size": size
            }
        )

    def memory_write(self):

        address = self._integer(self.memory_address.text())
        value = self._integer(self.memory_value.text())
        size = int(self.memory_size.currentText())

        self._execute(
            "MEMORY WRITE",
            lambda: self.controller.memory_write(
                address, value, size
            ),
            {
                "address": hex(address),
                "value": value,
                "size": size
            }
        )

    # ==================================================
    # DIGITAL LOGIC
    # ==================================================

    def _build_logic_tab(self):

        layout = self._new_tab("DIGITAL LOGIC")

        form = self._group(
            layout,
            "ALU / LOGIC OPERATIONS"
        )

        self.logic_operation = self._combo(
            form,
            "OPERATION",
            [
                "ADD", "SUB", "AND", "OR",
                "XOR", "NOT", "SHL", "SHR"
            ]
        )

        self.logic_a = self._line(form, "OPERAND A", "10")
        self.logic_b = self._line(form, "OPERAND B", "5")

        self._button(
            layout,
            "EXECUTE ALU",
            self.execute_alu
        )

        mux_form = self._group(
            layout,
            "MULTIPLEXER"
        )

        self.mux_inputs = self._line(
            mux_form, "INPUTS (comma separated)", "10,20,30,40"
        )

        self.mux_select = self._spin(
            mux_form, "SELECT INDEX", 0, 1024, 0
        )

        self._button(
            layout,
            "EXECUTE MUX",
            self.execute_mux
        )

        decoder_form = self._group(
            layout,
            "DECODER"
        )

        self.decoder_value = self._spin(
            decoder_form, "INPUT VALUE", 0, 1024, 3
        )

        self.decoder_bits = self._spin(
            decoder_form, "BIT WIDTH", 1, 16, 3
        )

        self._button(
            layout,
            "EXECUTE DECODER",
            self.execute_decoder
        )

        encoder_form = self._group(
            layout,
            "ENCODER / PRIORITY ENCODER"
        )

        self.encoder_inputs = self._line(
            encoder_form, "INPUTS (comma separated)", "0,1,0,0"
        )

        self.encoder_priority = self._combo(
            encoder_form, "ENCODER TYPE",
            ["STANDARD", "PRIORITY"]
        )

        self._button(
            layout,
            "EXECUTE ENCODER",
            self.execute_encoder
        )

        layout.addStretch()

    def execute_alu(self):

        operation = self.logic_operation.currentText()
        a = self._integer(self.logic_a.text())
        b = self._integer(self.logic_b.text())

        self._execute(
            "ALU EXECUTION",
            lambda: self.controller.execute_alu(operation, a, b),
            {
                "operation": operation,
                "operand_a": a,
                "operand_b": b
            }
        )

    def execute_mux(self):

        values = [
            self._integer(x)
            for x in self.mux_inputs.text().split(",")
            if x.strip()
        ]

        if not values:
            raise ValueError("MUX girişleri boş olamaz.")

        select = self.mux_select.value()

        self._execute(
            "MUX EXECUTION",
            lambda: self.controller.execute_mux(values, select),
            {
                "inputs": values,
                "select_index": select
            }
        )

    def execute_decoder(self):

        value = self.decoder_value.value()
        bits = self.decoder_bits.value()

        self._execute(
            "DECODER EXECUTION",
            lambda: self.controller.execute_decoder(value, bits),
            {
                "input": value,
                "bit_width": bits
            }
        )

    def execute_encoder(self):

        values = [
            self._integer(x)
            for x in self.encoder_inputs.text().split(",")
            if x.strip()
        ]

        if not values:
            raise ValueError("Encoder girişleri boş olamaz.")

        priority = (
            self.encoder_priority.currentText() == "PRIORITY"
        )

        self._execute(
            "ENCODER EXECUTION",
            lambda: self.controller.execute_encoder(
                values, priority
            ),
            {
                "inputs": values,
                "priority": priority
            }
        )

    # ==================================================
    # BUS
    # ==================================================

    def _build_bus_tab(self):

        layout = self._new_tab("BUS")

        form = self._group(
            layout,
            "BUS TRANSACTION"
        )

        self.bus_source = self._line(
            form, "SOURCE", "CPU"
        )

        self.bus_destination = self._line(
            form, "DESTINATION", "RAM"
        )

        self.bus_address = self._line(
            form, "ADDRESS", "0x1000"
        )

        self.bus_operation = self._combo(
            form,
            "OPERATION",
            ["READ", "WRITE", "IO_READ", "IO_WRITE"]
        )

        self.bus_data = self._line(
            form, "DATA", "123"
        )

        self._button(
            layout,
            "EXECUTE BUS TRANSFER",
            self.execute_bus
        )

        layout.addStretch()

    def execute_bus(self):

        source = self.bus_source.text().strip()
        destination = self.bus_destination.text().strip()
        address = self._integer(self.bus_address.text())
        operation = self.bus_operation.currentText()

        data = None

        if operation in ("WRITE", "IO_WRITE"):
            data = self._integer(self.bus_data.text())

        if not source or not destination:
            raise ValueError("Kaynak ve hedef belirtilmelidir.")

        self._execute(
            "BUS TRANSFER",
            lambda: self.controller.execute_lab(
                "bus",
                "transfer",
                source,
                destination,
                address,
                operation,
                data
            ),
            {
                "source": source,
                "destination": destination,
                "address": hex(address),
                "operation": operation,
                "data": data
            }
        )

    # ==================================================
    # INTERRUPTS
    # ==================================================

    def _build_interrupt_tab(self):

        layout = self._new_tab("INTERRUPTS")

        form = self._group(
            layout,
            "INTERRUPT REQUEST"
        )

        self.interrupt_vector = self._spin(
            form, "INTERRUPT VECTOR", 0, 255, 32
        )

        self.interrupt_priority = self._spin(
            form, "PRIORITY", 0, 255, 1
        )

        self.interrupt_source = self._line(
            form, "SOURCE", "GUI"
        )

        self._button(
            layout,
            "REQUEST INTERRUPT",
            self.request_interrupt
        )

        self._button(
            layout,
            "PROCESS NEXT INTERRUPT",
            self.process_interrupt
        )

        layout.addStretch()

    def request_interrupt(self):

        vector = self.interrupt_vector.value()
        priority = self.interrupt_priority.value()
        source = self.interrupt_source.text().strip()

        if not source:
            raise ValueError("Interrupt kaynağı belirtilmelidir.")

        self._execute(
            "INTERRUPT REQUEST",
            lambda: self.controller.request_interrupt(
                vector,
                priority,
                source
            ),
            {
                "vector": vector,
                "priority": priority,
                "source": source
            }
        )

    def process_interrupt(self):

        self._execute(
            "INTERRUPT PROCESSING",
            self.controller.process_interrupt
        )

    # ==================================================
    # I/O
    # ==================================================

    def _build_io_tab(self):

        layout = self._new_tab("I/O")

        register_form = self._group(
            layout,
            "REGISTER I/O DEVICE"
        )

        self.io_device_name = self._line(
            register_form, "DEVICE NAME", "KEYBOARD"
        )

        self.io_device_type = self._line(
            register_form, "DEVICE TYPE", "INPUT"
        )

        self.io_start_port = self._spin(
            register_form, "START PORT", 0, 65535, 100
        )

        self.io_end_port = self._spin(
            register_form, "END PORT", 0, 65535, 100
        )

        self._button(
            layout,
            "REGISTER DEVICE",
            self.register_io_device
        )

        access_form = self._group(
            layout,
            "I/O PORT ACCESS"
        )

        self.io_port = self._spin(
            access_form, "PORT", 0, 65535, 100
        )

        self.io_value = self._line(
            access_form, "OUTPUT DATA", "65"
        )

        buttons = QHBoxLayout()

        self._button(
            buttons, "READ INPUT PORT", self.io_input
        )

        self._button(
            buttons, "WRITE OUTPUT PORT", self.io_output
        )

        layout.addLayout(buttons)
        layout.addStretch()

    def register_io_device(self):

        name = self.io_device_name.text().strip()
        device_type = self.io_device_type.text().strip()
        start = self.io_start_port.value()
        end = self.io_end_port.value()

        if not name or not device_type:
            raise ValueError("Cihaz adı ve türü gereklidir.")

        if end < start:
            raise ValueError("Bitiş portu başlangıç portundan küçük.")

        self._execute(
            "I/O DEVICE REGISTRATION",
            lambda: self.controller.register_io_device(
                name,
                device_type,
                start,
                end
            ),
            {
                "name": name,
                "device_type": device_type,
                "start_port": start,
                "end_port": end
            }
        )

    def io_input(self):

        port = self.io_port.value()

        self._execute(
            "I/O INPUT",
            lambda: self.controller.io_input(port),
            {
                "port": port
            }
        )

    def io_output(self):

        port = self.io_port.value()
        value = self._integer(self.io_value.text())

        self._execute(
            "I/O OUTPUT",
            lambda: self.controller.io_output(port, value),
            {
                "port": port,
                "value": value
            }
        )

    # ==================================================
    # GPU COMPUTE
    # ==================================================

    def _build_gpu_tab(self):

        layout = self._new_tab("GPU COMPUTE")

        form = self._group(
            layout,
            "COMPUTE TEST CONFIGURATION"
        )

        self.gpu_test = self._combo(
            form,
            "TEST TYPE",
            ["VECTOR", "MATRIX", "ALL"]
        )

        self.gpu_vector_size = self._spin(
            form,
            "VECTOR SIZE",
            1,
            10000000,
            1000000
        )

        self.gpu_matrix_size = self._spin(
            form,
            "MATRIX DIMENSION",
            1,
            4096,
            512
        )

        self._button(
            layout,
            "RUN GPU / CPU COMPUTE TEST",
            self.execute_gpu
        )

        layout.addStretch()

    def execute_gpu(self):

        test = self.gpu_test.currentText()

        if test == "VECTOR":
            size = self.gpu_vector_size.value()

            callback = lambda: self.controller.execute_lab(
                "gpu_compute",
                "vector_test",
                size
            )

            details = {
                "test": test,
                "vector_size": size
            }

        elif test == "MATRIX":
            size = self.gpu_matrix_size.value()

            callback = lambda: self.controller.execute_lab(
                "gpu_compute",
                "matrix_test",
                size
            )

            details = {
                "test": test,
                "matrix_size": size
            }

        else:
            callback = lambda: self.controller.execute_lab(
                "gpu_compute",
                "run_all"
            )

            details = {
                "test": test
            }

        self._execute(
            "GPU COMPUTE: " + test,
            callback,
            details
        )

    # ==================================================
    # SYSTEM STATUS
    # ==================================================

    def refresh_status(self, preserve_output=False):

        previous_output = ""

        if preserve_output and hasattr(self, "output"):
            previous_output = self.output.toPlainText()

        try:
            status = self.controller.system_status()

            while self.status_grid.count():
                item = self.status_grid.takeAt(0)
                widget = item.widget()

                if widget:
                    widget.deleteLater()

            for index, (name, state) in enumerate(
                status["modules"].items()
            ):

                card = QFrame()
                card_layout = QVBoxLayout(card)

                name_label = QLabel(name.upper())
                name_label.setStyleSheet(
                    "font-weight: bold; color: #32c5f4;"
                )

                state_label = QLabel(str(state))
                state_label.setAlignment(Qt.AlignCenter)
                state_label.setWordWrap(True)
                state_label.setMaximumHeight(65)

                card_layout.addWidget(name_label)
                card_layout.addWidget(state_label)

                self.status_grid.addWidget(
                    card,
                    index // 4,
                    index % 4
                )

            if preserve_output:
                self.output.setPlainText(previous_output)
            else:
                self.output.setPlainText(
                    self._json_result(status)
                )

            return status

        except Exception as exc:

            if hasattr(self, "output"):
                self.output.setPlainText(
                    "SYSTEM STATUS ERROR\n\n" + str(exc)
                )

            self._log_live(
                "CENTRAL_CONTROL_STATUS_FAILED",
                {
                    "error_type": type(exc).__name__,
                    "error": str(exc)
                },
                severity="WARNING"
            )

            return None

    # ==================================================
    # LEGACY MODULE ACCESS
    # ==================================================

    def run_lab(self, name):

        self._execute(
            name.upper() + " MODULE",
            lambda: self.controller.run_module(name),
            {
                "module": name
            }
        )

    # ==================================================
    # WINDOW CLOSE
    # ==================================================

    def closeEvent(self, event):

        self._log_live(
            "CENTRAL_CONTROL_CLOSED",
            {
                "window": "CentralControl"
            }
        )

        event.accept()
