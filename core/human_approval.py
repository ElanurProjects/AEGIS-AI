from __future__ import annotations
from datetime import datetime, timezone, timedelta
from threading import RLock
from urllib.parse import urlsplit, urlunsplit
from uuid import uuid4


class HumanApprovalGate:
    ALLOWED_ACTIONS = {"BLOCK", "QUARANTINE", "ALLOW"}

    def __init__(self, approval_timeout_minutes=30):
        self._lock = RLock()
        self._requests = {}
        self._audit = []
        self._timeout = timedelta(minutes=approval_timeout_minutes)
        self._blocked_urls = set()
        self._quarantined_urls = set()
        self._allowed_urls = set()

    @staticmethod
    def _url_key(target):
        if not isinstance(target, str):
            raise ValueError("Security action requires a URL string")
        value = target.strip()
        parsed = urlsplit(value)
        if parsed.scheme.lower() not in ("http", "https") or not parsed.netloc:
            raise ValueError("Security action requires a valid HTTP or HTTPS URL")
        return urlunsplit((
            parsed.scheme.lower(),
            parsed.netloc.lower(),
            parsed.path.rstrip("/") or "/",
            parsed.query,
            ""
        ))

    def request_approval(self, action, target, reason,
                         risk_level="UNKNOWN", evidence=None):
        action = action.strip().upper()
        if action not in self.ALLOWED_ACTIONS:
            raise ValueError("Unsupported action")
        if not target or not reason:
            raise ValueError("Target and reason are required")

        now = datetime.now(timezone.utc)
        approval_id = str(uuid4())
        record = {
            "approval_id": approval_id,
            "action": action,
            "target": target,
            "reason": reason,
            "risk_level": risk_level,
            "evidence": evidence or {},
            "status": "PENDING",
            "created_at": now.isoformat(),
            "expires_at": (now + self._timeout).isoformat(),
            "reviewed_by": None,
            "reviewed_at": None,
        }
        with self._lock:
            self._requests[approval_id] = record
            self._audit.append({
                "event": "APPROVAL_REQUESTED",
                "approval_id": approval_id,
                "timestamp": now.isoformat(),
            })
        return dict(record)

    def resolve(self, approval_id, decision, reviewer, comment=""):
        decision = decision.strip().upper()
        if decision not in {"APPROVE", "REJECT"}:
            raise ValueError("Decision must be APPROVE or REJECT")
        if not reviewer or not reviewer.strip():
            raise ValueError("Reviewer identity required")

        with self._lock:
            record = self._requests.get(approval_id)
            if record is None:
                raise KeyError("Approval request not found")
            if record["status"] != "PENDING":
                raise ValueError("Request already resolved")

            now = datetime.now(timezone.utc)
            if now >= datetime.fromisoformat(record["expires_at"]):
                record["status"] = "EXPIRED"
                self._audit.append({
                    "event": "APPROVAL_EXPIRED",
                    "approval_id": approval_id,
                    "timestamp": now.isoformat(),
                })
                raise TimeoutError("Approval request expired")

            record["status"] = "APPROVED" if decision == "APPROVE" else "REJECTED"
            record["reviewed_by"] = reviewer
            record["reviewed_at"] = now.isoformat()
            record["review_comment"] = comment
            self._audit.append({
                "event": record["status"],
                "approval_id": approval_id,
                "reviewer": reviewer,
                "timestamp": now.isoformat(),
                "comment": comment,
            })
            return dict(record)

    def execute_approved_action(self, approval_id):
        with self._lock:
            record = self._requests.get(approval_id)
            if record is None:
                raise KeyError("Approval request not found")
            if record["status"] != "APPROVED":
                raise ValueError("Only approved requests can execute")

            action = record["action"]
            try:
                key = self._url_key(record["target"])

                if action == "BLOCK":
                    self._blocked_urls.add(key)
                    self._allowed_urls.discard(key)
                    self._quarantined_urls.discard(key)
                elif action == "ALLOW":
                    self._blocked_urls.discard(key)
                    self._quarantined_urls.discard(key)
                    self._allowed_urls.add(key)
                elif action == "QUARANTINE":
                    self._blocked_urls.discard(key)
                    self._allowed_urls.discard(key)
                    self._quarantined_urls.add(key)

                result = {
                    "success": True,
                    "status": "SUCCESS",
                    "action": action,
                    "target": key,
                    "scope": "AEGIS_APPLICATION_URL_POLICY",
                    "message": "AEGIS URL policy updated."
                }
            except Exception as exc:
                result = {
                    "success": False,
                    "status": "FAILED",
                    "action": action,
                    "target": str(record.get("target", "")),
                    "scope": "AEGIS_APPLICATION_URL_POLICY",
                    "message": str(exc)
                }

            record["action_result"] = result
            self._audit.append({
                "event": "SECURITY_ACTION_" + result["status"],
                "approval_id": approval_id,
                "action": action,
                "target": result["target"],
                "timestamp": datetime.now(timezone.utc).isoformat(),
                "message": result["message"],
            })
            return dict(result)

    def inspect_url(self, url):
        key = self._url_key(url)
        with self._lock:
            if key in self._blocked_urls:
                return {"status": "BLOCKED", "target": key}
            if key in self._quarantined_urls:
                return {"status": "QUARANTINED", "target": key}
            if key in self._allowed_urls:
                return {"status": "ALLOWED", "target": key}
        return {"status": "NOT_LISTED", "target": key}

    def is_approved(self, approval_id):
        with self._lock:
            record = self._requests.get(approval_id)
            return bool(record and record["status"] == "APPROVED")

    def get_pending(self):
        now = datetime.now(timezone.utc)
        with self._lock:
            for record in self._requests.values():
                if (record["status"] == "PENDING"
                        and now >= datetime.fromisoformat(record["expires_at"])):
                    record["status"] = "EXPIRED"
            return [
                dict(record) for record in self._requests.values()
                if record["status"] == "PENDING"
            ]

    def get_audit_log(self):
        with self._lock:
            return [dict(item) for item in self._audit]
