import re
from difflib import SequenceMatcher

from django.db import transaction

from apps.documents.models import DocumentAttachment, DocumentDuplicateMatch


def _normalized_text(value):
    return re.sub(r"\s+", " ", (value or "").lower()).strip()


def _similarity(left, right):
    left = _normalized_text(left)
    right = _normalized_text(right)
    if not left or not right:
        return 0.0
    return round(SequenceMatcher(None, left, right).ratio(), 6)


@transaction.atomic
def detect_duplicates(attachment, threshold=0.88, limit=25):
    """Compare an attachment with other documents in the same tenant."""

    threshold = min(0.999, max(0.5, float(threshold)))
    candidates = DocumentAttachment.objects.filter(
        request__organization_id=attachment.request.organization_id,
    ).exclude(pk=attachment.pk).only(
        "id", "request_id", "file_sha256", "extracted_text", "original_filename",
    )[: max(limit * 4, 100)]
    matches = []
    for candidate in candidates:
        source, target = (
            (attachment, candidate)
            if attachment.pk < candidate.pk
            else (candidate, attachment)
        )
        if attachment.file_sha256 and attachment.file_sha256 == candidate.file_sha256:
            similarity = 1.0
            match_type = DocumentDuplicateMatch.MatchType.EXACT
        else:
            similarity = _similarity(attachment.extracted_text, candidate.extracted_text)
            if similarity < threshold:
                continue
            match_type = DocumentDuplicateMatch.MatchType.NEAR
        match, _created = DocumentDuplicateMatch.objects.update_or_create(
            attachment=source,
            matched_attachment=target,
            defaults={"match_type": match_type, "similarity": similarity},
        )
        matches.append(match)
    return sorted(matches, key=lambda match: match.similarity, reverse=True)[:limit]
