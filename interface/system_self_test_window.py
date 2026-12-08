import traceback

from PySide6.QtCore import QThread, Signal
from PySide6.QtGui import QColor
from PySide6.QtWidgets import (
    QDialog, QVBoxLayout, QHBoxLayout, QLabel,
    QPushButton, QTableWidget, QTableWidgetItem,
    QHeaderView, QProgressBar, QMessageBox
)

from core.system_self_test import SystemSelfTest
from core.aegis_controller import controller


class SelfTestWorker(QThread):
    completed = Signal(dict)
    failed = Signal(str)

    def run(self):
        try:
            lab = SystemSelfTest(controller=controller)
            report = lab.run_all()
            self.completed.emit(report)
        except Exception:
            self.failed.emit(traceback.format_exc())


class SystemSelfTestWindow(QDialog):

    def __init__(self, parent=None, logger=None):
        super().__init__(parent)

        self.logger = logger
        self.worker = None

        self.setWindowTitle("AEGIS AI | System Self-Test")
        self.resize(1050, 720)
        self.setMinimumSize(850, 600)

        root = QVBoxLayout(self)

        heading = QLabel("SYSTEM SELF-TEST")
        heading.setStyleSheet(
            "font-size:25px;font-weight:900;"
            "color:#38bdf8;padding:8px;"
        )
        root.addWidget(heading)

        subtitle = QLabel(
            "CONTROLLER | NASM x86-64 | CPU | MEMORY | "
            "PIPELINE | SECURITY | OCR | EXPLAINABLE AI | SHA-256"
        )
        subtitle.setStyleSheet("color:#94a3b8;font-size:11px;padding:4px;")
        root.addWidget(subtitle)

        self.status_label = QLabel("SYSTEM STATUS: NOT TESTED")
        self.status_label.setStyleSheet(
            "font-size:18px;font-weight:bold;"
            "padding:14px;background:#172033;color:#e2e8f0;"
            "border-radius:6px;"
        )
        root.addWidget(self.status_label)

        metrics = QHBoxLayout()

        self.total_label = QLabel("TOTAL: 0")
        self.passed_label = QLabel("PASSED: 0")
        self.failed_label = QLabel("FAILED: 0")
        self.rate_label = QLabel("SUCCESS: 0%")

        for label in (
            self.total_label,
            self.passed_label,
            self.failed_label,
            self.rate_label,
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
            ["SYSTEM COMPONENT", "STATUS", "DURATION (MS)"]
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

        self.run_button = QPushButton("RUN SYSTEM SELF-TEST")
        self.run_button.clicked.connect(self.run_self_test)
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

    def run_self_test(self):
        if self.worker is not None and self.worker.isRunning():
            return

        self.run_button.setEnabled(False)
        self.run_button.setText("TESTS RUNNING...")
        self.table.setRowCount(0)
        self.progress.setValue(0)

        self.status_label.setText("SYSTEM STATUS: TESTING")
        self.status_label.setStyleSheet(
            "font-size:18px;font-weight:bold;"
            "padding:14px;background:#172033;color:#facc15;"
            "border-radius:6px;"
        )

        self.total_label.setText("TOTAL: 0")
        self.passed_label.setText("PASSED: 0")
        self.failed_label.setText("FAILED: 0")
        self.rate_label.setText("SUCCESS: RUNNING")
        self.report_label.setText("REPORT: Generating...")

        print(
            "[AEGIS LIVE] [SYSTEM SELF-TEST] Started",
            flush=True
        )

        self.worker = SelfTestWorker(self)
        self.worker.completed.connect(self.on_completed)
        self.worker.failed.connect(self.on_failed)
        self.worker.start()

    def on_completed(self, report):
        summary = report.get("summary", {})
        results = report.get("results", [])

        self.table.setRowCount(len(results))

        for row, result in enumerate(results):
            name = str(result.get("test", "UNKNOWN"))
            status = str(result.get("status", "UNKNOWN"))
            duration = str(result.get("duration_ms", 0))

            self.table.setItem(row, 0, QTableWidgetItem(name))
            self.table.setItem(row, 1, QTableWidgetItem(status))
            self.table.setItem(row, 2, QTableWidgetItem(duration))

            status_item = self.table.item(row, 1)
            status_item.setForeground(
                QColor("#22c55e")
                if status == "PASSED"
                else QColor("#ef4444")
            )

        total = summary.get("total_tests", len(results))
        passed = summary.get("passed", 0)
        failed = summary.get("failed", 0)
        rate = summary.get("success_rate", 0)
        overall = summary.get("overall_status", "UNKNOWN")

        self.total_label.setText(f"TOTAL: {total}")
        self.passed_label.setText(f"PASSED: {passed}")
        self.failed_label.setText(f"FAILED: {failed}")
        self.rate_label.setText(f"SUCCESS: {rate}%")
        self.progress.setValue(int(rate))

        if overall == "HEALTHY":
            self.status_label.setText("SYSTEM STATUS: HEALTHY")
            self.status_label.setStyleSheet(
                "font-size:18px;font-weight:bold;"
                "padding:14px;background:#14532d;color:#86efac;"
                "border-radius:6px;"
            )
        else:
            self.status_label.setText("SYSTEM STATUS: DEGRADED")
            self.status_label.setStyleSheet(
                "font-size:18px;font-weight:bold;"
                "padding:14px;background:#7f1d1d;color:#fecaca;"
                "border-radius:6px;"
            )

        report_path = report.get("report_path", "reports klasörü")
        self.report_label.setText(f"REPORT: {report_path}")

        self.run_button.setEnabled(True)
        self.run_button.setText("RUN SELF-TEST AGAIN")

        print(
            f"[AEGIS LIVE] [SYSTEM SELF-TEST] "
            f"{overall} | {passed}/{total} | {rate}%",
            flush=True
        )

        if self.logger is not None:
            try:
                self.logger.log_event(
                    event_type="SYSTEM_SELF_TEST_COMPLETED",
                    severity="NORMAL" if failed == 0 else "WARNING",
                    details={
                        "total": total,
                        "passed": passed,
                        "failed": failed,
                        "success_rate": rate,
                        "overall_status": overall,
                        "report_path": report_path,
                    }
                )
            except Exception as error:
                print("[SELF-TEST LOG ERROR]", error, flush=True)

        QMessageBox.information(
            self,
            "System Self-Test Completed",
            f"System: {overall}\n"
            f"Tests: {total}\n"
            f"Passed: {passed}\n"
            f"Failed: {failed}\n"
            f"Success rate: {rate}%\n\n"
            f"Report: {report_path}"
        )

    def on_failed(self, error):
        self.run_button.setEnabled(True)
        self.run_button.setText("RETRY SELF-TEST")
        self.status_label.setText("SYSTEM STATUS: ERROR")
        self.report_label.setText("REPORT: Self-test failed")

        print("[AEGIS SELF-TEST ERROR]", error, flush=True)

        QMessageBox.critical(
            self,
            "System Self-Test Error",
            error
        )
