from decimal import Decimal, InvalidOperation


def _request_value(document_request, field):
    if hasattr(document_request, field):
        value = getattr(document_request, field)
        if value is not None:
            return value
    extracted = document_request.ai_extracted_data or {}
    if field in extracted:
        return extracted[field]
    lowered = {str(key).lower(): value for key, value in extracted.items()}
    return lowered.get(field.lower())


def _coerce_pair(actual, expected):
    try:
        return Decimal(str(actual)), Decimal(str(expected))
    except (InvalidOperation, TypeError, ValueError):
        return str(actual).casefold(), str(expected).casefold()


def evaluate_rule(document_request, rule):
    if not isinstance(rule, dict) or not rule.get("field"):
        return False
    actual = _request_value(document_request, rule["field"])
    operator = rule.get("operator", "eq").lower()
    expected = rule.get("value")

    if operator == "exists":
        return actual is not None
    if actual is None:
        return False
    if operator in {"in", "not_in"}:
        values = expected if isinstance(expected, (list, tuple, set)) else [expected]
        matched = any(_coerce_pair(actual, item)[0] == _coerce_pair(actual, item)[1] for item in values)
        return not matched if operator == "not_in" else matched
    if operator == "contains":
        return str(expected).casefold() in str(actual).casefold()

    left, right = _coerce_pair(actual, expected)
    if operator == "eq":
        return left == right
    if operator == "neq":
        return left != right
    if operator == "gt":
        return left > right
    if operator == "gte":
        return left >= right
    if operator == "lt":
        return left < right
    if operator == "lte":
        return left <= right
    return False


def evaluate_condition_rules(document_request, rules):
    """Evaluate a JSON rule tree without executing arbitrary expressions."""

    if not rules:
        return True
    if not isinstance(rules, dict):
        return False
    if "all" in rules:
        return all(evaluate_condition_rules(document_request, item) for item in rules["all"])
    if "any" in rules:
        return any(evaluate_condition_rules(document_request, item) for item in rules["any"])
    if "not" in rules:
        return not evaluate_condition_rules(document_request, rules["not"])
    return evaluate_rule(document_request, rules)
