from decimal import Decimal, InvalidOperation

from django.db import transaction

from apps.approvals.models import (
    ApprovalPolicy,
    ApprovalPolicyEvaluation,
)


def extract_amount_from_request(document_request):
    """
    Reads amount from AI extracted data.

    Supported keys:
    - amount
    - total
    - invoice_amount
    - bill_amount
    - payment_amount
    """

    data = document_request.ai_extracted_data or {}

    possible_keys = [
        "amount",
        "total",
        "invoice_amount",
        "bill_amount",
        "payment_amount",
    ]

    for key in possible_keys:
        value = data.get(key)

        if value in [None, ""]:
            continue

        try:
            cleaned_value = str(value).replace(",", "").replace("Rs.", "").replace("₹", "").strip()
            return Decimal(cleaned_value)
        except (InvalidOperation, ValueError):
            continue

    return None


def get_matching_policy(document_request):
    organization = document_request.organization
    amount = extract_amount_from_request(document_request)

    policies = ApprovalPolicy.objects.select_related(
        "assign_workflow",
        "fixed_approver",
    ).filter(
        organization=organization,
        is_active=True,
    ).order_by(
        "priority_order",
        "name",
    )

    for policy in policies:
        if not policy.matches_category(document_request.category):
            continue

        if not policy.matches_priority(document_request.priority):
            continue

        if not policy.matches_risk(document_request.risk_level):
            continue

        if not policy.matches_amount(amount):
            continue

        return policy, amount

    return None, amount


def evaluate_policy_conditions(policy, *, amount, category, priority, risk_level):
    """Evaluate one policy without mutating a request or writing history."""

    checks = {
        "category": {
            "configured": bool(policy.category),
            "value": category,
            "expected": policy.category or None,
            "matched": policy.matches_category(category),
        },
        "priority": {
            "configured": bool(policy.priority),
            "value": priority,
            "expected": policy.priority or None,
            "matched": policy.matches_priority(priority),
        },
        "risk_level": {
            "configured": bool(policy.risk_level),
            "value": risk_level,
            "expected": policy.risk_level or None,
            "matched": policy.matches_risk(risk_level),
        },
        "amount": {
            "configured": policy.min_amount is not None or policy.max_amount is not None,
            "value": amount,
            "min": policy.min_amount,
            "max": policy.max_amount,
            "matched": policy.matches_amount(amount),
        },
    }

    return {
        "policy_id": policy.id,
        "policy_name": policy.name,
        "is_active": policy.is_active,
        "priority_order": policy.priority_order,
        "matched": all(item["matched"] for item in checks.values()),
        "checks": checks,
        "actions": {
            "workflow": policy.assign_workflow.name if policy.assign_workflow_id else None,
            "set_priority": policy.set_priority or None,
            "fixed_approver": (
                policy.fixed_approver.display_name
                if policy.fixed_approver_id
                else None
            ),
        },
    }


def simulate_policy_rules(
    organization,
    *,
    amount=None,
    category="",
    priority="",
    risk_level="",
    policy=None,
):
    """Test policy rules using supplied inputs without changing database state."""

    if amount in [None, ""]:
        parsed_amount = None
    else:
        try:
            parsed_amount = Decimal(str(amount).replace(",", "").strip())
        except (InvalidOperation, ValueError):
            raise ValueError("Amount must be a valid number.")

    if policy is not None:
        policies = [policy]
    else:
        policies = ApprovalPolicy.objects.select_related(
            "assign_workflow",
            "fixed_approver",
        )
        if organization is not None:
            policies = policies.filter(organization=organization)
        policies = policies.filter(is_active=True).order_by("priority_order", "name")

    evaluations = [
        evaluate_policy_conditions(
            item,
            amount=parsed_amount,
            category=category,
            priority=priority,
            risk_level=risk_level,
        )
        for item in policies
    ]
    matched_policy = next(
        (item for item in evaluations if item["matched"]),
        None,
    )

    return {
        "inputs": {
            "amount": parsed_amount,
            "category": category,
            "priority": priority,
            "risk_level": risk_level,
        },
        "matched_policy": matched_policy,
        "evaluations": evaluations,
    }


@transaction.atomic
def apply_policy_to_request(document_request):
    """
    Applies first matching policy to a draft request.

    Actions:
    - Auto assign workflow
    - Auto set priority
    - Store fixed approver into evaluation record
    """

    old_priority = document_request.priority
    old_workflow = document_request.workflow

    policy, amount = get_matching_policy(document_request)

    if not policy:
        ApprovalPolicyEvaluation.objects.create(
            request=document_request,
            policy=None,
            matched=False,
            extracted_amount=amount,
            old_priority=old_priority,
            new_priority=document_request.priority,
            old_workflow=old_workflow,
            new_workflow=document_request.workflow,
            notes="No matching policy found.",
        )

        return {
            "matched": False,
            "policy": None,
            "amount": amount,
            "changed": False,
            "fixed_approver": None,
        }

    changed = False

    if policy.assign_workflow and document_request.workflow_id != policy.assign_workflow_id:
        document_request.workflow = policy.assign_workflow
        changed = True

    if policy.set_priority and document_request.priority != policy.set_priority:
        document_request.priority = policy.set_priority
        changed = True

    if changed:
        document_request.save(
            update_fields=[
                "workflow",
                "priority",
                "updated_at",
            ]
        )

    ApprovalPolicyEvaluation.objects.create(
        request=document_request,
        policy=policy,
        matched=True,
        extracted_amount=amount,
        old_priority=old_priority,
        new_priority=document_request.priority,
        old_workflow=old_workflow,
        new_workflow=document_request.workflow,
        fixed_approver=policy.fixed_approver,
        notes=f"Matched policy: {policy.name}",
    )

    return {
        "matched": True,
        "policy": policy,
        "amount": amount,
        "changed": changed,
        "fixed_approver": policy.fixed_approver,
    }


def get_latest_fixed_approver_from_policy(document_request):
    evaluation = (
        document_request.policy_evaluations.select_related("fixed_approver")
        .filter(
            matched=True,
            fixed_approver__isnull=False,
        )
        .order_by("-evaluated_at")
        .first()
    )

    if evaluation:
        return evaluation.fixed_approver

    return None
