from datetime import datetime, timezone


class AegisExecutionFeedback:
    """Evaluates execution status, routing consistency and analysis uncertainty."""

    FAILURE_STATES = {
        "ERROR", "FAILED", "FAILURE",
        "EXECUTION_FAILED", "PERCEPTION_FAILED"
    }

    def evaluate(
        self,
        execution_result,
        feature_result,
        final_reasoning,
        selected_path,
        mux_path,
        engine_invocations
    ):
        issues = []
        recommendations = []

        execution_is_dict = isinstance(execution_result, dict)
        if not execution_is_dict:
            issues.append("EXECUTION_RESULT_INVALID")
            execution_success = False
        else:
            status = str(execution_result.get("status", "")).upper()
            execution_success = status not in self.FAILURE_STATES

            if not execution_success:
                issues.append("EXECUTION_ENGINE_REPORTED_FAILURE")

        route_consistent = selected_path == mux_path
        if not route_consistent:
            issues.append("AI_MUX_PATH_MISMATCH")

        single_execution = engine_invocations == 1
        if not single_execution:
            issues.append("UNEXPECTED_ENGINE_INVOCATION_COUNT")

        feature_completed = (
            isinstance(feature_result, dict)
            and feature_result.get("status") == "FEATURE_EXTRACTION_COMPLETED"
        )
        if not feature_completed:
            issues.append("FEATURE_ANALYSIS_INCOMPLETE")

        reasoning_completed = (
            isinstance(final_reasoning, dict)
            and final_reasoning.get("reasoning_status") == "REASONING_COMPLETED"
        )
        if not reasoning_completed:
            issues.append("FINAL_REASONING_INCOMPLETE")

        uncertainties = []
        concerns = []

        if isinstance(final_reasoning, dict):
            raw_uncertainties = final_reasoning.get("uncertainties", [])
            raw_concerns = final_reasoning.get("concerns", [])

            if isinstance(raw_uncertainties, list):
                uncertainties = raw_uncertainties
            if isinstance(raw_concerns, list):
                concerns = raw_concerns

        if uncertainties:
            issues.append("ANALYSIS_UNCERTAINTY_PRESENT")
            recommendations.append("REVIEW_UNCERTAINTIES")

        if concerns:
            recommendations.append("REVIEW_SECURITY_CONCERNS")

        if not execution_success:
            recommendations.append("INVESTIGATE_EXECUTION_FAILURE")

        if not route_consistent:
            recommendations.append("VERIFY_MUX_ROUTING")

        if not feature_completed or not reasoning_completed:
            recommendations.append("REPEAT_INCOMPLETE_ANALYSIS_AFTER_REVIEW")

        if not single_execution:
            recommendations.append("AUDIT_ENGINE_INVOCATION_COUNT")

        review_required = bool(issues or concerns or uncertainties)

        return {
            "status": "FEEDBACK_COMPLETED",
            "execution_success": execution_success,
            "route_consistent": route_consistent,
            "single_engine_execution": single_execution,
            "feature_analysis_completed": feature_completed,
            "final_reasoning_completed": reasoning_completed,
            "uncertainties": uncertainties,
            "concerns": concerns,
            "issues": issues,
            "recommendations": recommendations,
            "retry_required": not execution_success or not feature_completed or not reasoning_completed,
            "retry_authorized": False,
            "review_required": review_required,
            "security_verdict": "NOT_DECIDED",
            "evaluated_at": datetime.now(timezone.utc).isoformat()
        }
