import json
import logging
from datetime import datetime, timezone


class StructuredJsonFormatter(logging.Formatter):
    """Emit one JSON object per log line for ingestion by log platforms."""

    def format(self, record):
        payload = {
            "timestamp": datetime.now(timezone.utc).isoformat(),
            "level": record.levelname,
            "logger": record.name,
            "message": record.getMessage(),
        }
        for field in (
            "event",
            "request_id",
            "trace_id",
            "method",
            "path",
            "status_code",
            "duration_ms",
            "user_id",
            "exception_type",
        ):
            value = getattr(record, field, None)
            if value is not None:
                payload[field] = value
        if record.exc_info:
            payload["exception"] = self.formatException(record.exc_info)
        return json.dumps(payload, default=str, separators=(",", ":"))
