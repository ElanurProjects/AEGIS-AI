import sys
import traceback

from PySide6.QtCore import QThread, Signal
from PySide6.QtWidgets import (
    QDialog, QVBoxLayout, QHBoxLayout, QLabel,
    QPushButton, QTableWidget, QTableWidgetItem,
    QHeaderView, QProgressBar, QMessageBox
)

from core.benchmark_lab import BenchmarkLab
from core.aegis_controller import controller


class BenchmarkWorker(QThread):
    completed = Signal(dict)
    failed = Signal(str)

    def run(self):
        try:
            lab = BenchmarkLab(controller=controller)
            report = lab.run_all()
            self.completed.emit(report)
        except Exception:
            self.failed.emit(traceback.format_exc())


class BenchmarkWindow(QDialog):

    def __init__(self, parent=None, logger=None):
        super().__init__(parent)

        self.logger = logger
        self.worker = None

        self.setWindowTitle("AEGIS AI | Benchmark & Testing Lab")
        self.resize(1050, 720)
        self.setMinimumSize(850, 600)

        root = QVBoxLayout(self)

        heading = QLabel("BENCHMARK & TESTING LAB")
        heading.setStyleSheet(
            "font-size:24px;font-weight:900;color:#38bdf8;padding:8px;"
        )
        root.addWidget(heading)

        subtitle = QLabel(
            "PYTHON ALU  |  NASM x86-64  |  CPU  |  MEMORY  |  SECURITY  |  OCR  |  SHA-256"
        )
        subtitle.setStyleSheet("color:#94a3b8;font-size:11px;padding:4px;")
        root.addWidget(subtitle)

        metrics = QHBoxLayout()

        self.total_label = QLabel("TOTAL: 0")
        self.passed_label = QLabel("PASSED: 0")
        self.failed_label = QLabel("FAILED: 0")
        self.rate_label = QLabel("SUCCESS: 0%")

        for label in (
            self.total_label,
            self.passed_label,
            self.failed_label,
            self.rate_label
        ):
            label.setStyleSheet(
                "font-size:15px;font-weight:bold;"
                "padding:12px;background:#172033;color:#e2e8f0;"
                "border-radius:6px;"
            )
            metrics.addWidget(label)

        root.addLayout(metrics)

        self.progress = QProgressBar()
        self.progress.setRange(0, 100)
        self.progress.setValue(0)
        root.addWidget(self.progress)

        self.table = QTableWidget(0, 3)
        self.table.setHorizontalHeaderLabels(
            ["TEST MODULE", "STATUS", "DURATION (MS)"]
        )
        self.table.horizontalHeader().setSectionResizeMode(
            0, QHeaderView.Stretch
        )
        self.table.horizontalHeader().setSectionResizeMode(
            1, QHeaderView.ResizeToContents
        )
        self.table.horizontalHeader().setSectionResizeMode(
            2, QHeaderView.ResizeToContents
        )
        self.table.setAlternatingRowColors(True)
        self.table.setStyleSheet(
            "QTableWidget {background:#0f172a;color:#e2e8f0;"
            "gridline-color:#334155;font-size:12px;}"
            "QHeaderView::section {background:#1e293b;"
            "color:#38bdf8;padding:8px;font-weight:bold;}"
        )
        root.addWidget(self.table, 1)

        self.report_label = QLabel("REPORT: Not generated")
        self.report_label.setWordWrap(True)
        self.report_label.setStyleSheet("color:#94a3b8;padding:6px;")
        root.addWidget(self.report_label)

        buttons = QHBoxLayout()

        self.run_button = QPushButton("RUN BENCHMARK")
        self.run_button.clicked.connect(self.run_benchmark)
        self.run_button.setStyleSheet(
            "QPushButton {background:#0369a1;color:white;"
            "font-weight:bold;padding:12px;border-radius:5px;}"
            "QPushButton:hover {background:#0284c7;}"
            "QPushButton:disabled {background:#475569;}"
        )

        close_button = QPushButton("CLOSE")
        close_button.clicked.connect(self.close)

        buttons.addWidget(self.run_button)
        buttons.addWidget(close_button)
        root.addLayout(buttons)

    def run_benchmark(self):
        if self.worker is not None and self.worker.isRunning():
            return

        self.run_button.setEnabled(False)
        self.run_button.setText("TESTS RUNNING...")
        self.table.setRowCount(0)
        self.progress.setValue(0)

        self.total_label.setText("TOTAL: 0")
        self.passed_label.setText("PASSED: 0")
        self.failed_label.setText("FAILED: 0")
        self.rate_label.setText("SUCCESS: RUNNING")
        self.report_label.setText("REPORT: Generating...")

        print(
            "[AEGIS LIVE] [BENCHMARK] GUI benchmark started",
            flush=True
        )

        self.worker = BenchmarkWorker(self)
        self.worker.completed.connect(self.on_completed)
        self.worker.failed.connect(self.on_failed)
        self.worker.start()

    def on_completed(self, report):
        summary = report.get("summary", {})
        results = report.get("results", [])

        self.table.setRowCount(len(results))

        for row, result in enumerate(results):
            name = str(result.get("name", "UNKNOWN"))
            status = str(result.get("status", "UNKNOWN"))
            duration = str(result.get("duration_ms", 0))

            self.table.setItem(row, 0, QTableWidgetItem(name))
            self.table.setItem(row, 1, QTableWidgetItem(status))
            self.table.setItem(row, 2, QTableWidgetItem(duration))

            status_item = self.table.item(row, 1)

            if status == "PASSED":
                status_item.setForeground(
                    __import__("PySide6.QtGui", fromlist=["QColor"]).QColor("#22c55e")
                )
            else:
                status_item.setForeground(
                    __import__("PySide6.QtGui", fromlist=["QColor"]).QColor("#ef4444")
                )

        total = summary.get("total_tests", len(results))
        passed = summary.get("passed", 0)
        failed = summary.get("failed", 0)
        rate = summary.get("success_rate", 0)

        self.total_label.setText(f"TOTAL: {total}")
        self.passed_label.setText(f"PASSED: {passed}")
        self.failed_label.setText(f"FAILED: {failed}")
        self.rate_label.setText(f"SUCCESS: {rate}%")

        self.progress.setValue(int(rate))

        self.report_label.setText(
            "REPORT: reports klasörüne JSON raporu kaydedildi."
        )

        self.run_button.setEnabled(True)
        self.run_button.setText("RUN BENCHMARK AGAIN")

        print(
            f"[AEGIS LIVE] [BENCHMARK] GUI completed: "
            f"{passed}/{total} | {rate}%",
            flush=True
        )

        if self.logger is not None:
            try:
                self.logger.log_event(
                    event_type="GUI_BENCHMARK_COMPLETED",
                    severity="NORMAL" if failed == 0 else "WARNING",
                    details={
                        "total": total,
                        "passed": passed,
                        "failed": failed,
                        "success_rate": rate
                    }
                )
            except Exception as error:
                print("[BENCHMARK LOG ERROR]", error, flush=True)

        QMessageBox.information(
            self,
            "Benchmark Completed",
            f"Tests: {total}\n"
            f"Passed: {passed}\n"
            f"Failed: {failed}\n"
            f"Success rate: {rate}%"
        )

    def on_failed(self, error):
        self.run_button.setEnabled(True)
        self.run_button.setText("RETRY BENCHMARK")
        self.rate_label.setText("SUCCESS: ERROR")
        self.report_label.setText("REPORT: Benchmark failed")

        print("[AEGIS BENCHMARK ERROR]", error, flush=True)

        QMessageBox.critical(
            self,
            "Benchmark Error",
            error
        )
