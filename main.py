
import sys
import subprocess
from pathlib import Path

from PySide6.QtWidgets import (
    QApplication,
    QMessageBox
)

from interface.dashboard import DashboardWindow


def main():

    project_dir = Path(__file__).resolve().parent
    terminal_script = project_dir / "terminal_monitor.py"

    terminal_process = None

    app = QApplication(sys.argv)

    app.setApplicationName("AEGIS AI")
    app.setApplicationVersion("2.0.0")
    app.setOrganizationName("AEGIS AI Cyber Defense")
    app.setStyle("Fusion")

    try:

        if not terminal_script.is_file():
            raise FileNotFoundError(
                f"Terminal monitor bulunamadı:\n{terminal_script}"
            )

        # Ayrı siyah CMD penceresini başlat.
        terminal_command = (
            f'"{sys.executable}" "{terminal_script}"'
        )

        terminal_process = subprocess.Popen(
            [
                "cmd.exe",
                "/k",
                terminal_command
            ],
            cwd=str(project_dir),
            creationflags=subprocess.CREATE_NEW_CONSOLE
        )

        # Ana masaüstü arayüzünü başlat.
        window = DashboardWindow()
        window.show()

        result = app.exec()

        return result

    except Exception as error:

        QMessageBox.critical(
            None,
            "AEGIS AI - System Error",
            str(error)
        )

        return 1

    finally:

        # Arayüz kapandığında terminal sürecini kapat.
        if terminal_process is not None:

            try:
                terminal_process.terminate()
                terminal_process.wait(timeout=3)

            except subprocess.TimeoutExpired:
                terminal_process.kill()

            except Exception:
                pass


if __name__ == "__main__":
    sys.exit(main())




