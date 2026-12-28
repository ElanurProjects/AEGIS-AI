from __future__ import annotations
from datetime import datetime, timezone, timedelta
from threading import RLock
from uuid import uuid4


class HumanApprovalGate:
    ALLOWED_ACTIONS = {"BLOCK", "QUARANTINE", "ALLOW"}

    def __init__(self, approval_timeout_minutes=30):
        self._lock = RLock()
        self._requests = {}
        self._audit = []
        self._timeout = timedelta(minutes=approval_timeout_minutes)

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
                raise TimeoutError("Approval request expired")

            record["status"] = (
                "APPROVED" if decision == "APPROVE" else "REJECTED"
            )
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
