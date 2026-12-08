import logging
import subprocess
from pathlib import Path

from django.conf import settings

logger = logging.getLogger(__name__)

try:
    from docx import Document
except ImportError:  # pragma: no cover - exercised through the returned error
    Document = None


def _clean_lines(lines):
    return "\n".join(line.strip() for line in lines if line and line.strip()).strip()


def extract_text_from_docx(file_path):
    if Document is None:
        return {
            "success": False,
            "text": "",
            "error": "python-docx is required to extract DOCX files.",
        }

    try:
        document = Document(file_path)
        lines = [paragraph.text for paragraph in document.paragraphs]

        for table in document.tables:
            for row in table.rows:
                lines.append(" | ".join(cell.text for cell in row.cells))

        text = _clean_lines(lines)
        return {
            "success": bool(text),
            "text": text,
            "error": "" if text else "No readable text found in DOCX file.",
        }
    except Exception as exc:
        logger.exception("DOCX extraction failed: %s", exc)
        return {
            "success": False,
            "text": "",
            "error": str(exc),
        }


def extract_text_from_doc(file_path):
    extractor = getattr(settings, "LEGACY_DOC_EXTRACTOR_COMMAND", "antiword")
    if not extractor:
        return {
            "success": False,
            "text": "",
            "error": "No legacy DOC extractor is configured.",
        }

    try:
        completed = subprocess.run(
            [extractor, file_path],
            capture_output=True,
            check=False,
            text=True,
            timeout=getattr(settings, "WORD_EXTRACTION_TIMEOUT", 30),
        )
    except FileNotFoundError:
        return {
            "success": False,
            "text": "",
            "error": (
                f"Legacy DOC extractor '{extractor}' was not found. "
                "Install antiword or configure LEGACY_DOC_EXTRACTOR_COMMAND."
            ),
        }
    except subprocess.TimeoutExpired:
        return {
            "success": False,
            "text": "",
            "error": "Legacy DOC extraction timed out.",
        }
    except Exception as exc:
        logger.exception("DOC extraction failed: %s", exc)
        return {
            "success": False,
            "text": "",
            "error": str(exc),
        }

    text = _clean_lines(completed.stdout.splitlines())
    if completed.returncode != 0 or not text:
        error = completed.stderr.strip() or "No readable text found in DOC file."
        return {
            "success": False,
            "text": "",
            "error": error,
        }

    return {
        "success": True,
        "text": text,
        "error": "",
    }


def extract_text_from_word_document(file_path, filename):
    extension = Path(filename).suffix.lower()
    if extension == ".docx":
        return extract_text_from_docx(file_path)
    if extension == ".doc":
        return extract_text_from_doc(file_path)

    return {
        "success": False,
        "text": "",
        "error": f"Unsupported Word document type: {extension or 'unknown'}.",
    }
