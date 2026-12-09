import hashlib
import re

from apps.search_app.models import SemanticDocumentIndex
from apps.search_app.services.search_engine import get_scoped_documents


TOKEN_PATTERN = re.compile(r"[a-z0-9]{3,}")


def _tokens(text):
    return sorted(set(TOKEN_PATTERN.findall((text or "").lower())))


def _source_text(attachment):
    request = attachment.request
    return " ".join(
        filter(
            None,
            [
                attachment.original_filename,
                attachment.file_type,
                attachment.extracted_text,
                attachment.ai_summary,
                attachment.ai_category,
                attachment.risk_notes,
                request.title,
                request.description,
            ],
        )
    )


def index_attachment(attachment):
    source = _source_text(attachment)
    source_hash = hashlib.sha256(source.encode("utf-8")).hexdigest()
    index, _ = SemanticDocumentIndex.objects.update_or_create(
        attachment=attachment,
        defaults={"tokens": _tokens(source), "source_hash": source_hash},
    )
    return index


def _apply_filters(queryset, filters):
    filters = filters or {}
    allowed = {
        "status": "request__status",
        "risk_level": "risk_level",
        "category": "request__category",
        "priority": "request__priority",
        "department": "request__department_id",
    }
    for key, field in allowed.items():
        if filters.get(key) not in (None, ""):
            queryset = queryset.filter(**{field: filters[key]})
    if filters.get("date_from"):
        queryset = queryset.filter(created_at__date__gte=filters["date_from"])
    if filters.get("date_to"):
        queryset = queryset.filter(created_at__date__lte=filters["date_to"])
    return queryset


def semantic_search(user, query, filters=None, limit=25, minimum_score=0.1):
    terms = set(_tokens(query))
    if not terms:
        return []
    queryset = _apply_filters(get_scoped_documents(user), filters)
    results = []
    for attachment in queryset.select_related("request").prefetch_related("semantic_index")[:500]:
        index = getattr(attachment, "semantic_index", None) or index_attachment(attachment)
        indexed_tokens = set(index.tokens or [])
        overlap = terms & indexed_tokens
        score = len(overlap) / len(terms)
        if score < minimum_score:
            continue
        results.append(
            {
                "id": attachment.pk,
                "filename": attachment.original_filename,
                "request_id": attachment.request_id,
                "request_number": attachment.request.request_number,
                "score": round(score, 4),
                "matched_terms": sorted(overlap),
                "created_at": attachment.created_at.isoformat(),
            }
        )
    results.sort(key=lambda item: (-item["score"], item["created_at"]))
    return results[:limit]
