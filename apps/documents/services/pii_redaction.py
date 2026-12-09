import re


PATTERNS = (
    ("EMAIL", re.compile(r"\b[\w.+-]+@[\w.-]+\.[A-Za-z]{2,}\b")),
    ("PHONE", re.compile(r"(?<!\d)(?:\+?\d[\d ()-]{7,}\d)(?!\d)")),
    ("CARD_NUMBER", re.compile(r"(?<!\d)(?:\d[ -]?){13,19}(?!\d)")),
    ("GOVERNMENT_ID", re.compile(r"\b\d{4}[ -]?\d{4}[ -]?\d{4}\b")),
)


def _mask(value):
    compact = re.sub(r"\s+", "", value)
    if len(compact) <= 4:
        return "*" * len(compact)
    return "*" * (len(compact) - 4) + compact[-4:]


def scan_and_redact_text(text):
    text = text or ""
    matches = []
    for pii_type, pattern in PATTERNS:
        for match in pattern.finditer(text):
            matches.append((match.start(), match.end(), pii_type, match.group(0)))
    matches.sort(key=lambda item: (item[0], -(item[1] - item[0])))
    selected = []
    end = -1
    for start, stop, pii_type, value in matches:
        if start < end:
            continue
        selected.append((start, stop, pii_type, value))
        end = stop
    chunks = []
    cursor = 0
    findings = []
    for start, stop, pii_type, value in selected:
        chunks.append(text[cursor:start])
        chunks.append(f"[REDACTED:{pii_type}]")
        findings.append({
            "type": pii_type,
            "start": start,
            "end": stop,
            "masked_value": _mask(value),
        })
        cursor = stop
    chunks.append(text[cursor:])
    return {
        "redacted_text": "".join(chunks),
        "pii_types": sorted({item["type"] for item in findings}),
        "findings": findings,
        "finding_count": len(findings),
    }
