
import json

from PySide6.QtWidgets import (
    QDialog, QVBoxLayout, QHBoxLayout, QGridLayout,
    QLabel, QPushButton, QComboBox, QLineEdit,
    QTextEdit, QTabWidget, QFrame, QMessageBox,
    QTableWidget, QTableWidgetItem, QHeaderView
)
from PySide6.QtCore import Qt

from ai_engine.ai_intelligence_lab import (
    AIIntelligenceLab,
    LearningMethods
)


class AIIntelligenceWindow(QDialog):

    def __init__(self, parent=None):
        super().__init__(parent)

        self.lab = AIIntelligenceLab()

        self.setWindowTitle("AEGIS AI | Intelligence Laboratory")
        self.resize(1150, 780)
        self.setMinimumSize(900, 650)

        self.setStyleSheet("""
            QDialog {
                background: #07111f;
                color: #e6f1ff;
            }
            QLabel {
                color: #e6f1ff;
                font-size: 13px;
            }
            QFrame#Panel {
                background: #0d1b2c;
                border: 1px solid #20354d;
                border-radius: 10px;
            }
            QTabWidget::pane {
                border: 1px solid #20354d;
                background: #091626;
            }
            QTabBar::tab {
                background: #102238;
                color: #a9bfd5;
                padding: 12px 20px;
                margin-right: 3px;
            }
            QTabBar::tab:selected {
                background: #087da5;
                color: white;
            }
            QLineEdit, QTextEdit, QComboBox {
                background: #07111f;
                color: white;
                border: 1px solid #29435e;
                border-radius: 6px;
                padding: 9px;
            }
            QPushButton {
                background: #087da5;
                color: white;
                border: none;
                border-radius: 6px;
                padding: 10px 16px;
                font-weight: bold;
            }
            QPushButton:hover {
                background: #109bc8;
            }
            QTableWidget {
                background: #091626;
                color: white;
                gridline-color: #29435e;
                border: 1px solid #29435e;
            }
            QHeaderView::section {
                background: #102238;
                color: #45c8f2;
                padding: 7px;
                border: none;
            }
        """)

        self.build_ui()

    def panel(self, title):
        frame = QFrame()
        frame.setObjectName("Panel")
        layout = QVBoxLayout(frame)

        heading = QLabel(title)
        heading.setStyleSheet(
            "font-size:17px;font-weight:bold;color:#45c8f2;"
        )
        layout.addWidget(heading)

        return frame, layout

    def build_ui(self):
        root = QVBoxLayout(self)

        header = QLabel("AEGIS AI INTELLIGENCE LAB")
        header.setStyleSheet(
            "font-size:25px;font-weight:bold;color:#45c8f2;"
        )

        subtitle = QLabel(
            "Machine Learning • Neural Architectures • Attention • Multi-Agent"
        )
        subtitle.setStyleSheet("color:#91a9c2;")

        root.addWidget(header)
        root.addWidget(subtitle)

        self.tabs = QTabWidget()
        root.addWidget(self.tabs)

        self.build_learning_tab()
        self.build_architecture_tab()
        self.build_attention_tab()
        self.build_agent_tab()
        self.build_adaptation_tab()

    # -------------------------------------------------
    # LEARNING METHODS
    # -------------------------------------------------

    def build_learning_tab(self):
        page = QFrame()
        layout = QVBoxLayout(page)

        panel, box = self.panel("LEARNING METHODS")
        box.addWidget(QLabel(
            "Bir metin girerek Zero-shot, One-shot ve Few-shot "
            "sınıflandırmasını karşılaştır."
        ))

        self.learning_input = QLineEdit()
        self.learning_input.setPlaceholderText(
            "Örnek: CPU cache latency and processor performance"
        )
        box.addWidget(self.learning_input)

        self.example_input = QLineEdit()
        self.example_input.setPlaceholderText(
            "Örnek metin (One-shot / Few-shot için)"
        )
        box.addWidget(self.example_input)

        self.example_label = QComboBox()
        self.example_label.addItems([
            "architecture", "security", "performance", "ai"
        ])
        box.addWidget(self.example_label)

        buttons = QHBoxLayout()

        zero = QPushButton("ZERO-SHOT")
        one = QPushButton("ONE-SHOT")
        few = QPushButton("FEW-SHOT")

        zero.clicked.connect(lambda: self.classify("zero"))
        one.clicked.connect(lambda: self.classify("one"))
        few.clicked.connect(lambda: self.classify("few"))

        buttons.addWidget(zero)
        buttons.addWidget(one)
        buttons.addWidget(few)

        box.addLayout(buttons)

        self.learning_result = QTextEdit()
        self.learning_result.setReadOnly(True)
        box.addWidget(self.learning_result)

        layout.addWidget(panel)
        self.tabs.addTab(page, "Learning Lab")

    def classify(self, method):
        text = self.learning_input.text().strip()

        if not text:
            QMessageBox.warning(self, "Input", "Bir metin gir.")
            return

        example_text = self.example_input.text().strip()
        example = {
            "text": example_text,
            "label": self.example_label.currentText()
        }

        if method == "zero":
            result = LearningMethods.zero_shot(text)

        elif method == "one":
            if not example_text:
                QMessageBox.warning(
                    self, "Example", "One-shot için örnek gir."
                )
                return
            result = LearningMethods.one_shot(text, example)

        else:
            if not example_text:
                QMessageBox.warning(
                    self, "Example", "Few-shot için örnek gir."
                )
                return

            examples = [
                example,
                {
                    "text": "network intrusion malware attack",
                    "label": "security"
                },
                {
                    "text": "slow processor latency benchmark",
                    "label": "performance"
                }
            ]
            result = LearningMethods.few_shot(text, examples)

        self.learning_result.setPlainText(
            json.dumps(result, indent=4, ensure_ascii=False)
        )

    # -------------------------------------------------
    # NEURAL ARCHITECTURES
    # -------------------------------------------------

    def build_architecture_tab(self):
        page = QFrame()
        layout = QVBoxLayout(page)

        panel, box = self.panel("NEURAL NETWORK ARCHITECTURES")

        table = QTableWidget(3, 4)
        table.setHorizontalHeaderLabels([
            "Architecture", "Example", "Purpose", "Attention"
        ])

        data = [
            [
                "Encoder-only", "BERT",
                "Input understanding", "Bidirectional"
            ],
            [
                "Decoder-only", "GPT",
                "Text generation", "Causal"
            ],
            [
                "Encoder-Decoder", "T5",
                "Input-to-output", "Bidirectional + Causal"
            ]
        ]

        for row, values in enumerate(data):
            for col, value in enumerate(values):
                table.setItem(
                    row, col, QTableWidgetItem(value)
                )

        table.horizontalHeader().setSectionResizeMode(
            QHeaderView.Stretch
        )

        box.addWidget(table)

        info = QLabel(
            "BERT: Metni anlamaya odaklanır.\n"
            "GPT: Sıradaki token'ı tahmin ederek metin üretir.\n"
            "T5: Girdiyi hedef çıktıya dönüştürür."
        )
        info.setStyleSheet("font-size:14px;padding:15px;")
        box.addWidget(info)

        layout.addWidget(panel)
        self.tabs.addTab(page, "Architecture Lab")

    # -------------------------------------------------
    # ATTENTION
    # -------------------------------------------------

    def build_attention_tab(self):
        page = QFrame()
        layout = QVBoxLayout(page)

        panel, box = self.panel("ATTENTION MECHANISM")

        attention = self.lab.neural.explain_attention()

        for key, value in attention.items():
            row = QLabel(f"{key.upper()}  →  {value}")
            row.setStyleSheet(
                "font-size:15px;padding:12px;"
                "background:#102238;border-radius:6px;"
            )
            box.addWidget(row)

        explanation = QLabel(
            "Attention genel işleyişi:\n\n"
            "1. Query: Aranan bilgiyi temsil eder.\n"
            "2. Key: Her token'ın eşleşme bilgisini taşır.\n"
            "3. Value: Aktarılacak bilgiyi taşır.\n"
            "4. Ağırlıklar hesaplanır ve Value vektörleri birleştirilir."
        )
        explanation.setWordWrap(True)
        explanation.setStyleSheet("font-size:14px;padding:15px;")
        box.addWidget(explanation)

        layout.addWidget(panel)
        self.tabs.addTab(page, "Attention Lab")

    # -------------------------------------------------
    # MULTI AGENT
    # -------------------------------------------------

    def build_agent_tab(self):
        page = QFrame()
        layout = QVBoxLayout(page)

        panel, box = self.panel("MULTI-AGENT TASK CENTER")

        self.agent_task = QLineEdit()
        self.agent_task.setPlaceholderText(
            "Agent'lara gönderilecek görevi yaz..."
        )
        box.addWidget(self.agent_task)

        self.agent_selector = QComboBox()
        self.agent_selector.addItem("All Agents", "all")
        self.agent_selector.addItem("Security Agent", "security")
        self.agent_selector.addItem("Architecture Agent", "architecture")
        self.agent_selector.addItem("Performance Agent", "performance")
        box.addWidget(self.agent_selector)

        buttons = QHBoxLayout()

        dispatch = QPushButton("SEND TASK")
        status = QPushButton("AGENT STATUS")

        dispatch.clicked.connect(self.dispatch_agent)
        status.clicked.connect(self.show_agent_status)

        buttons.addWidget(dispatch)
        buttons.addWidget(status)
        box.addLayout(buttons)

        self.agent_result = QTextEdit()
        self.agent_result.setReadOnly(True)
        box.addWidget(self.agent_result)

        layout.addWidget(panel)
        self.tabs.addTab(page, "Multi-Agent Lab")

    def dispatch_agent(self):
        task = self.agent_task.text().strip()

        if not task:
            QMessageBox.warning(self, "Task", "Bir görev gir.")
            return

        selected = self.agent_selector.currentData()

        if selected == "all":
            result = self.lab.multi_agent.run_all(task)
        else:
            result = self.lab.multi_agent.dispatch(selected, task)

        self.agent_result.setPlainText(
            json.dumps(result, indent=4, ensure_ascii=False)
        )

    def show_agent_status(self):
        result = self.lab.multi_agent.status()
        self.agent_result.setPlainText(
            json.dumps(result, indent=4, ensure_ascii=False)
        )

    # -------------------------------------------------
    # MODEL ADAPTATION
    # -------------------------------------------------

    def build_adaptation_tab(self):
        page = QFrame()
        layout = QVBoxLayout(page)

        panel, box = self.panel("MODEL ADAPTATION METHODS")

        methods = self.lab.adaptation.compare()

        for name, details in methods.items():
            label = QLabel(
                f"{name.upper()}\n"
                f"{details['method']}\n"
                f"Changes weights: {details['changes_weights']}"
            )
            label.setWordWrap(True)
            label.setStyleSheet(
                "background:#102238;padding:12px;border-radius:6px;"
            )
            box.addWidget(label)

        box.addWidget(QLabel(
            "Fine-tuning veri kontrolü (JSON formatında):"
        ))

        self.training_input = QTextEdit()
        self.training_input.setPlaceholderText(
            '[{"text":"CPU cache","label":"architecture"},'
            '{"text":"network attack","label":"security"}]'
        )
        self.training_input.setMaximumHeight(130)
        box.addWidget(self.training_input)

        validate = QPushButton("VALIDATE DATASET")
        validate.clicked.connect(self.validate_dataset)
        box.addWidget(validate)

        self.dataset_result = QTextEdit()
        self.dataset_result.setReadOnly(True)
        self.dataset_result.setMaximumHeight(130)
        box.addWidget(self.dataset_result)

        layout.addWidget(panel)
        self.tabs.addTab(page, "Adaptation Lab")

    def validate_dataset(self):
        try:
            data = json.loads(self.training_input.toPlainText())

            if not isinstance(data, list):
                raise ValueError("JSON bir liste olmalı.")

            result = self.lab.adaptation.fine_tuning_demo(data)

            self.dataset_result.setPlainText(
                json.dumps(result, indent=4, ensure_ascii=False)
            )

        except Exception as error:
            QMessageBox.warning(
                self, "Dataset Error", str(error)
            )
