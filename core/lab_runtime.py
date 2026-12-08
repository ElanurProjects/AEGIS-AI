
from threading import RLock
from datetime import datetime
import traceback
import sys


class LabRuntime:
    """
    AEGIS AI - CENTRAL LAB RUNTIME

    Lab Registration
    Lab Execution
    Result Management
    Error Management
    Runtime Statistics
    Event History
    Central Security Logger
    Live Console Output
    """

    def __init__(self, logger=None):

        self.lock = RLock()

        # Controller import edilmez.
        # Logger dışarıdan bağlanır.
        self.controller = None
        self.logger = logger

        self.labs = {}
        self.results = {}
        self.history = []

        self.execution_count = 0
        self.success_count = 0
        self.failure_count = 0

        self.active_lab = None

    # ==================================================
    # LOGGER CONNECTION
    # ==================================================

    def set_logger(self, logger, controller=None):

        with self.lock:
            self.logger = logger
            self.controller = controller

        return self.logger is not None

    # ==================================================
    # CENTRAL LOGGER + LIVE CONSOLE
    # ==================================================

    def _console(
        self,
        event,
        lab,
        success=True,
        message=None
    ):

        timestamp = datetime.now().strftime(
            "%Y-%m-%d %H:%M:%S"
        )

        status = "SUCCESS" if success else "ERROR"

        output = (
            f"[{timestamp}] "
            f"[LAB RUNTIME] "
            f"[{lab}] "
            f"[{status}] "
            f"{event}"
        )

        if message is not None:
            output += f" | {message}"

        severity = "NORMAL" if success else "WARNING"

        payload = {
            "source": "LAB",
            "module": "LAB_RUNTIME",
            "lab": str(lab),
            "status": status,
            "message": (
                str(message)
                if message is not None
                else None
            )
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
                    output,
                    file=sys.stdout,
                    flush=True
                )

        except Exception as error:

            print(
                f"{output} | LOGGER ERROR: {error}",
                file=sys.stdout,
                flush=True
            )

    # ==================================================
    # REGISTRATION
    # ==================================================

    def register(self, name, lab):

        name = str(name).strip().upper()

        if not name:
            raise ValueError(
                "Laboratuvar adı boş olamaz."
            )

        if lab is None:
            raise ValueError(
                "Laboratuvar nesnesi boş olamaz."
            )

        with self.lock:

            if name in self.labs:
                raise ValueError(
                    f"Laboratuvar zaten kayıtlı: {name}"
                )

            self.labs[name] = lab

            self._event(
                "LAB_REGISTERED",
                name,
                True
            )

        self._console(
            "LAB_REGISTERED",
            name,
            True
        )

        return True

    def unregister(self, name):

        name = str(name).strip().upper()

        with self.lock:

            if name not in self.labs:
                return False

            if self.active_lab == name:
                raise RuntimeError(
                    f"Çalışan laboratuvar kaldırılamaz: {name}"
                )

            del self.labs[name]

            self._event(
                "LAB_UNREGISTERED",
                name,
                True
            )

        self._console(
            "LAB_UNREGISTERED",
            name,
            True
        )

        return True

    # ==================================================
    # EXECUTION
    # ==================================================

    def execute(self, name, method=None, *args, **kwargs):

        name = str(name).strip().upper()

        if method is None:
            method = "status"

        if not isinstance(method, str) or not method:
            raise ValueError(
                "Geçerli bir laboratuvar metodu belirtilmelidir."
            )

        with self.lock:

            if name not in self.labs:
                raise KeyError(
                    f"Laboratuvar bulunamadı: {name}"
                )

            if self.active_lab is not None:
                raise RuntimeError(
                    f"Başka laboratuvar çalışıyor: {self.active_lab}"
                )

            lab = self.labs[name]

            if not hasattr(lab, method):
                raise AttributeError(
                    f"{name} içinde {method} metodu bulunamadı."
                )

            function = getattr(lab, method)

            if not callable(function):
                raise TypeError(
                    f"{method} çağrılabilir bir metot değil."
                )

            self.active_lab = name
            self.execution_count += 1

        self._event(
            "LAB_EXECUTION_STARTED",
            name,
            True,
            f"Method: {method}"
        )

        self._console(
            "LAB_EXECUTION_STARTED",
            name,
            True,
            f"Method: {method}"
        )

        try:

            result = function(*args, **kwargs)

            with self.lock:

                self.success_count += 1

                self.results[name] = {
                    "success": True,
                    "method": method,
                    "result": result,
                    "timestamp": datetime.now().isoformat()
                }

                self._event(
                    "LAB_EXECUTED",
                    name,
                    True,
                    f"Method: {method}"
                )

            self._console(
                "LAB_EXECUTION_COMPLETED",
                name,
                True,
                (
                    f"Method: {method} | "
                    f"Result: {self._format_result(result)}"
                )
            )

            return result

        except Exception as exc:

            error = {
                "type": type(exc).__name__,
                "message": str(exc),
                "traceback": traceback.format_exc()
            }

            with self.lock:

                self.failure_count += 1

                self.results[name] = {
                    "success": False,
                    "method": method,
                    "error": error,
                    "timestamp": datetime.now().isoformat()
                }

                self._event(
                    "LAB_EXECUTION_FAILED",
                    name,
                    False,
                    str(exc)
                )

            self._console(
                "LAB_EXECUTION_FAILED",
                name,
                False,
                f"{type(exc).__name__}: {exc}"
            )

            raise

        finally:

            with self.lock:

                if self.active_lab == name:
                    self.active_lab = None

    # ==================================================
    # RESULT FORMATTING
    # ==================================================

    @staticmethod
    def _format_result(result, max_length=500):

        try:
            text = repr(result)

        except Exception:
            text = str(type(result).__name__)

        if len(text) > max_length:
            text = text[:max_length] + "..."

        return text

    # ==================================================
    # MULTI LAB EXECUTION
    # ==================================================

    def execute_sequence(self, sequence):

        sequence = list(sequence)

        results = []

        self._event(
            "LAB_SEQUENCE_STARTED",
            "MULTI_LAB",
            True,
            f"Lab count: {len(sequence)}"
        )

        self._console(
            "LAB_SEQUENCE_STARTED",
            "MULTI_LAB",
            True,
            f"Lab count: {len(sequence)}"
        )

        for item in sequence:

            try:

                if isinstance(item, dict):

                    name = item["name"]
                    method = item.get("method", "status")
                    args = item.get("args", [])
                    kwargs = item.get("kwargs", {})

                else:

                    name = item
                    method = "status"
                    args = []
                    kwargs = {}

                if not isinstance(args, (list, tuple)):
                    raise TypeError(
                        "Lab arguments must be a list or tuple."
                    )

                if not isinstance(kwargs, dict):
                    raise TypeError(
                        "Lab keyword arguments must be a dictionary."
                    )

                result = self.execute(
                    name,
                    method,
                    *args,
                    **kwargs
                )

                results.append({
                    "lab": str(name).upper(),
                    "success": True,
                    "result": result
                })

            except Exception as exc:

                results.append({
                    "lab": (
                        str(item.get("name", "UNKNOWN")).upper()
                        if isinstance(item, dict)
                        else str(item).upper()
                    ),
                    "success": False,
                    "error": str(exc)
                })

        successful = sum(
            1 for item in results
            if item["success"]
        )

        failed = len(results) - successful

        self._event(
            "LAB_SEQUENCE_COMPLETED",
            "MULTI_LAB",
            failed == 0,
            f"Successful: {successful} | Failed: {failed}"
        )

        self._console(
            "LAB_SEQUENCE_COMPLETED",
            "MULTI_LAB",
            failed == 0,
            f"Successful: {successful} | Failed: {failed}"
        )

        return results

    # ==================================================
    # EVENTS
    # ==================================================

    def _event(
        self,
        event,
        lab,
        success,
        message=None
    ):

        with self.lock:

            self.history.append({
                "event": event,
                "lab": lab,
                "success": success,
                "message": message,
                "timestamp": datetime.now().isoformat()
            })

    def get_history(self):

        with self.lock:
            return list(self.history)

    def get_results(self):

        with self.lock:
            return dict(self.results)

    # ==================================================
    # STATUS
    # ==================================================

    def status(self):

        with self.lock:

            return {
                "unit": "AEGIS LAB RUNTIME",
                "registered_labs": list(self.labs.keys()),
                "lab_count": len(self.labs),
                "active_lab": self.active_lab,
                "execution_count": self.execution_count,
                "success_count": self.success_count,
                "failure_count": self.failure_count,
                "success_rate": round(
                    self.success_count
                    / self.execution_count * 100,
                    2
                ) if self.execution_count else 0
            }

    # ==================================================
    # RESET
    # ==================================================

    def reset_statistics(self):

        with self.lock:

            if self.active_lab is not None:
                raise RuntimeError(
                    "Çalışan laboratuvar varken istatistikler sıfırlanamaz."
                )

            self.execution_count = 0
            self.success_count = 0
            self.failure_count = 0

            self.results.clear()
            self.history.clear()

        self._console(
            "RUNTIME_STATISTICS_RESET",
            "SYSTEM",
            True
        )


# ==================================================
# SELF TEST
# ==================================================

if __name__ == "__main__":

    class ExampleLab:

        def run(self, value):
            return value * 2

        def status(self):
            return {"status": "READY"}

    runtime = LabRuntime()

    runtime.register(
        "EXAMPLE",
        ExampleLab()
    )

    print("\n--- LAB EXECUTION ---")

    print(
        runtime.execute(
            "EXAMPLE",
            "run",
            25
        )
    )

    print("\n--- RUNTIME STATUS ---")

    print(runtime.status())

    print("\n--- EXECUTION HISTORY ---")

    print(runtime.get_history())
