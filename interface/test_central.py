import sys
from PySide6.QtWidgets import QApplication
from interface.central_control import CentralControl

app = QApplication(sys.argv)

window = CentralControl()
window.resize(1100, 750)
window.show()

sys.exit(app.exec())