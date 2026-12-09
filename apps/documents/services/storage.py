import shutil
import tempfile
from contextlib import contextmanager
from pathlib import Path


@contextmanager
def local_file_path(file_field):
    """Yield a local path for local or S3-compatible Django storage."""

    try:
        path = file_field.path
    except (AttributeError, NotImplementedError, ValueError):
        path = None
    if path:
        yield path
        return

    suffix = Path(file_field.name or "document.bin").suffix
    temporary = tempfile.NamedTemporaryFile(prefix="docflow-", suffix=suffix, delete=False)
    temporary_path = temporary.name
    try:
        with file_field.open("rb") as source:
            shutil.copyfileobj(source, temporary)
        temporary.close()
        yield temporary_path
    finally:
        try:
            Path(temporary_path).unlink(missing_ok=True)
        except OSError:
            pass
