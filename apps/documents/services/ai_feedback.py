from django.db.models import Q
from django.utils import timezone

from apps.documents.models import AIEvaluationRun, AIModelDriftSnapshot


def _output_value(evaluation, key):
    output = evaluation.output_snapshot or {}
    return str(output.get(key, output.get(f"ai_{key}", "")) or "").strip()


def record_human_feedback(
    evaluation,
    reviewer,
    *,
    score=None,
    feedback="",
    feedback_label="",
    expected_category="",
    expected_risk_level="",
):
    disagreement = False
    comparisons = (
        (expected_category, _output_value(evaluation, "category")),
        (expected_risk_level, _output_value(evaluation, "risk_level")),
    )
    supplied = [(expected, actual) for expected, actual in comparisons if expected]
    if supplied:
        disagreement = any(expected.lower() != actual.lower() for expected, actual in supplied)
    evaluation.reviewer = reviewer
    evaluation.feedback = feedback or ""
    evaluation.feedback_label = feedback_label or ""
    evaluation.expected_category = expected_category or ""
    evaluation.expected_risk_level = expected_risk_level or ""
    evaluation.is_correct = not disagreement if supplied else None
    evaluation.score = float(score) if score is not None else evaluation.score
    evaluation.status = AIEvaluationRun.Status.REVIEWED
    evaluation.reviewed_at = timezone.now()
    evaluation.save(
        update_fields=[
            "reviewer", "feedback", "feedback_label", "expected_category",
            "expected_risk_level", "is_correct", "score", "status", "reviewed_at",
        ]
    )
    return evaluation


def compute_model_drift(organization, model_version=None, since=None):
    queryset = AIEvaluationRun.objects.filter(
        attachment__request__organization=organization,
    )
    if model_version:
        queryset = queryset.filter(model_version=model_version)
    if since:
        queryset = queryset.filter(created_at__gte=since)
    evaluations = list(queryset)
    reviewed = [item for item in evaluations if item.reviewed_at]
    disagreements = [item for item in reviewed if item.is_correct is False]
    scores = [item.score for item in reviewed if item.score is not None]
    resolved_model = model_version or (evaluations[0].model_version if evaluations else "unknown")
    snapshot = AIModelDriftSnapshot.objects.create(
        organization=organization,
        model_version=resolved_model,
        window_start=since,
        window_end=timezone.now(),
        evaluation_count=len(evaluations),
        reviewed_count=len(reviewed),
        disagreement_count=len(disagreements),
        disagreement_rate=(len(disagreements) / len(reviewed)) if reviewed else 0,
        average_score=(sum(scores) / len(scores)) if scores else None,
    )
    return snapshot
