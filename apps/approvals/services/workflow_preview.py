from types import SimpleNamespace

from apps.approvals.services.condition_engine import evaluate_condition_rules


def preview_workflow(workflow, values):
    request = SimpleNamespace(
        title=values.get("title", ""),
        description=values.get("description", ""),
        category=values.get("category", ""),
        priority=values.get("priority", ""),
        ai_extracted_data=values.get("ai_extracted_data") or {},
    )
    steps = list(workflow.steps.order_by("step_order"))
    return preview_workflow_definition(
        workflow_id=workflow.pk,
        workflow_version=workflow.version,
        steps=steps,
        values=values,
    )


def preview_workflow_definition(*, workflow_id, workflow_version, steps, values):
    request = SimpleNamespace(
        title=values.get("title", ""),
        description=values.get("description", ""),
        category=values.get("category", ""),
        priority=values.get("priority", ""),
        ai_extracted_data=values.get("ai_extracted_data") or {},
    )
    matched = [step for step in steps if evaluate_condition_rules(request, step.condition_rules)]
    matched_ids = {step.pk for step in matched}
    stages = []
    seen_groups = set()
    for step in matched:
        stage_key = ("parallel", step.parallel_group) if step.parallel_group else ("sequential", step.step_order)
        if stage_key in seen_groups:
            continue
        seen_groups.add(stage_key)
        stage_steps = [
            item for item in matched
            if (("parallel", item.parallel_group) if item.parallel_group else ("sequential", item.step_order)) == stage_key
        ]
        stages.append({
            "mode": "parallel" if step.parallel_group else "sequential",
            "parallel_group": step.parallel_group or None,
            "step_orders": [item.step_order for item in stage_steps],
        })
    stages.sort(key=lambda stage: min(stage["step_orders"]))
    return {
        "workflow_id": workflow_id,
        "workflow_version": workflow_version,
        "active_step_orders": [step.step_order for step in matched],
        "skipped_step_orders": [step.step_order for step in steps if step.pk not in matched_ids],
        "stages": stages,
        "has_active_steps": bool(matched),
    }
