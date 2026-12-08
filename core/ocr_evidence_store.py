
import hashlib
import json

from pathlib import Path
from datetime import datetime, timezone
from threading import RLock


class OCREvidenceStore:

    def __init__(self, storage_path="reports/ocr_evidence.json"):
        self.storage_path = Path(storage_path)
        self.storage_path.parent.mkdir(parents=True, exist_ok=True)
        self.lock = RLock()
        self.records = self._load()

    def _load(self):
        if not self.storage_path.exists():
            return []

        try:
            with self.storage_path.open("r", encoding="utf-8") as file:
                data = json.load(file)

            return data if isinstance(data, list) else []

        except (OSError, json.JSONDecodeError):
            return []

    @staticmethod
    def calculate_hash(file_path):
        digest = hashlib.sha256()

        with open(file_path, "rb") as file:
            for chunk in iter(lambda: file.read(1024 * 1024), b""):
                digest.update(chunk)

        return digest.hexdigest()

    def _save(self):
        temporary = self.storage_path.with_suffix(".tmp")

        with temporary.open("w", encoding="utf-8") as file:
            json.dump(
                self.records,
                file,
                ensure_ascii=False,
                indent=4
            )

        temporary.replace(self.storage_path)

    def register(self, file_path, analysis_id=None):
        path = Path(file_path)

        if not path.is_file():
            raise FileNotFoundError(str(path))

        record = {
            "file_name": path.name,
            "file_path": str(path.resolve()),
            "sha256": self.calculate_hash(path),
            "file_size": path.stat().st_size,
            "registered_at": datetime.now(timezone.utc).isoformat(),
            "analysis_id": analysis_id
        }

        with self.lock:
            self.records.append(record)
            self._save()

        return dict(record)

    def verify(self, file_path):
        path = Path(file_path)

        if not path.is_file():
            return {
                "exists": False,
                "unchanged": False
            }

        current_hash = self.calculate_hash(path)

        with self.lock:
            matches = [
                record for record in self.records
                if record["sha256"] == current_hash
            ]

        return {
            "exists": True,
            "unchanged": bool(matches),
            "sha256": current_hash,
            "matching_records": len(matches)
        }

    def get_all(self):
        with self.lock:
            return [dict(record) for record in self.records]
