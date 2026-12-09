from decimal import Decimal

from django.utils import timezone

from apps.approvals.models import ApprovalRiskAssessment, RiskLevel, RequestPriority


def _factor(code, weight, reason, triggered):
    return {"code": code, "weight": weight, "reason": reason, "triggered": triggered}


def calculate_risk_assessment(document_request):
    factors = [
        _factor("URGENT_PRIORITY", 0.35, "Urgent requests need accelerated review.", document_request.priority == RequestPriority.URGENT),
        _factor("HIGH_PRIORITY", 0.20, "High priority requests need additional scrutiny.", document_request.priority == RequestPriority.HIGH),
        _factor("SENSITIVE_CATEGORY", 0.15, "Sensitive categories require enhanced review.", document_request.category in {"CONTRACT", "MEDICAL", "HR_DOCUMENT"}),
        _factor("HIGH_VALUE", 0.20, "A high extracted amount can indicate material exposure.", _high_value(document_request)),
        _factor("ATTACHMENT_REVIEW", 0.15, "An attachment is awaiting AI or human review.", _attachment_needs_review(document_request)),
        _factor("PII_PRESENT", 0.10, "Detected personal data increases privacy handling risk.", _pii_present(document_request)),
    ]
    score = min(1.0, round(0.15 + sum(item["weight"] for item in factors if item["triggered"]), 2))
    if score >= 0.7:
        level, action = RiskLevel.HIGH, "MANUAL_REVIEW_AND_ESCALATION"
    elif score >= 0.4:
        level, action = RiskLevel.MEDIUM, "SECOND_APPROVER_RECOMMENDED"
    else:
        level, action = RiskLevel.LOW, "STANDARD_REVIEW"
    triggered = [item["reason"] for item in factors if item["triggered"]]
    return {
        "score": score,
        "level": level,
        "factors": factors,
        "rationale": " ".join(triggered) or "No elevated risk signals were detected.",
        "recommended_action": action,
        "model_version": "rules-v1",
        "assessed_at": timezone.now(),
    }


def _high_value(document_request):
    values = document_request.ai_extracted_data or {}
    for key in ("amount", "total", "invoice_total", "value"):
        try:
            if Decimal(str(values.get(key, 0)).replace(",", "")) >= Decimal("100000"):
                return True
        except (ArithmeticError, TypeError, ValueError):
            continue
    return False


def _attachment_needs_review(document_request):
    return document_request.attachments.filter(
        ai_review_status="PENDING"
    ).exists() or document_request.attachments.filter(
        virus_scan_status__in=["PENDING", "SCANNING", "ERROR"]
    ).exists()


def _pii_present(document_request):
    return document_request.attachments.filter(
        privacy_scan__finding_count__gt=0
    ).exists()


def assess_request_risk(document_request, assessed_by=None):
    result = calculate_risk_assessment(document_request)
    assessment, _ = ApprovalRiskAssessment.objects.update_or_create(
        request=document_request,
        defaults={**result, "assessed_by": assessed_by},
    )
    document_request.risk_level = result["level"]
    document_request.risk_notes = result["rationale"]
    document_request.save(update_fields=["risk_level", "risk_notes", "updated_at"])
    return assessment
