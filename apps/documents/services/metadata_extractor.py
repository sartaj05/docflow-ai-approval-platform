import re


EMAIL_RE = re.compile(r"\b[\w.+-]+@[\w.-]+\.[A-Za-z]{2,}\b")
DATE_RE = re.compile(r"\b(?:\d{1,2}[/-]){2}\d{2,4}\b|\b\d{4}-\d{2}-\d{2}\b")
AMOUNT_RE = re.compile(r"(?:[$€£₹]|INR\s*)\s?[\d,]+(?:\.\d{1,2})?")
REFERENCE_RE = re.compile(r"\b(?:invoice|ref(?:erence)?|po|contract)[\s:#-]*([A-Za-z0-9-]+)", re.I)


def extract_document_metadata(text, filename=""):
    text = text or ""
    lower = text.casefold()
    name = (filename or "").casefold()
    combined = f"{name} {lower}"
    type_keywords = {
        "INVOICE": ("invoice", "bill", "tax invoice"),
        "CONTRACT": ("contract", "agreement", "terms and conditions"),
        "LEAVE_REQUEST": ("leave request", "vacation", "absence"),
        "MEDICAL": ("medical", "diagnosis", "patient", "prescription"),
        "PURCHASE_ORDER": ("purchase order", "po number", "vendor"),
    }
    document_type = "GENERAL"
    hits = 0
    for candidate, keywords in type_keywords.items():
        score = sum(combined.count(keyword) for keyword in keywords)
        if score > hits:
            document_type, hits = candidate, score
    fields = {
        "emails": sorted(set(EMAIL_RE.findall(text)))[:20],
        "dates": sorted(set(DATE_RE.findall(text)))[:20],
        "amounts": sorted(set(AMOUNT_RE.findall(text)))[:20],
        "references": sorted(set(match.group(1) for match in REFERENCE_RE.finditer(text)))[:20],
    }
    signal_count = sum(bool(values) for values in fields.values())
    confidence = min(0.95, 0.45 + (0.1 * hits) + (0.05 * signal_count))
    if not text.strip():
        confidence = 0
    return {
        "document_type": document_type,
        "confidence": round(confidence, 2),
        "fields": fields,
        "source": "RULES",
        "needs_review": confidence < 0.65,
    }
