import requests
from django.conf import settings


def translate_document_text(text, target_language, source_language="auto"):
    if not text or not target_language:
        return {"success": True, "text": text or "", "status": "NOT_REQUESTED", "error": ""}
    if source_language == target_language:
        return {"success": True, "text": text, "status": "COMPLETED", "error": ""}
    if not getattr(settings, "TRANSLATION_ENABLED", False):
        return {"success": True, "text": "", "status": "NOT_REQUESTED", "error": "Translation is disabled."}

    endpoint = getattr(settings, "TRANSLATION_SERVICE_URL", "").rstrip("/")
    if not endpoint:
        return {"success": False, "text": "", "status": "FAILED", "error": "Translation service URL is not configured."}
    try:
        response = requests.post(
            endpoint,
            json={
                "q": text,
                "source": source_language or "auto",
                "target": target_language,
                "format": "text",
            },
            timeout=getattr(settings, "TRANSLATION_TIMEOUT", 20),
        )
        response.raise_for_status()
        translated = response.json().get("translatedText", "")
        if not translated:
            raise ValueError("Translation service returned no translated text.")
        return {"success": True, "text": translated, "status": "COMPLETED", "error": ""}
    except Exception as exc:
        return {"success": False, "text": "", "status": "FAILED", "error": str(exc)}
