from django.db import migrations


REQUEST_VECTOR = """
to_tsvector(
    'simple',
    coalesce(title, '') || ' ' ||
    coalesce(description, '') || ' ' ||
    coalesce(ai_summary, '') || ' ' ||
    coalesce(ai_category, '') || ' ' ||
    coalesce(risk_notes, '')
)
"""

DOCUMENT_VECTOR = """
to_tsvector(
    'simple',
    coalesce(original_filename, '') || ' ' ||
    coalesce(file_type, '') || ' ' ||
    coalesce(extracted_text, '') || ' ' ||
    coalesce(ai_summary, '') || ' ' ||
    coalesce(ai_category, '') || ' ' ||
    coalesce(risk_notes, '')
)
"""


def create_full_text_indexes(apps, schema_editor):
    if schema_editor.connection.vendor != "postgresql":
        return

    schema_editor.execute(
        f"CREATE INDEX IF NOT EXISTS approvals_request_fts_gin_idx "
        f"ON approvals_documentrequest USING gin ({REQUEST_VECTOR})"
    )
    schema_editor.execute(
        f"CREATE INDEX IF NOT EXISTS documents_attachment_fts_gin_idx "
        f"ON documents_documentattachment USING gin ({DOCUMENT_VECTOR})"
    )


def remove_full_text_indexes(apps, schema_editor):
    if schema_editor.connection.vendor != "postgresql":
        return

    schema_editor.execute("DROP INDEX IF EXISTS approvals_request_fts_gin_idx")
    schema_editor.execute("DROP INDEX IF EXISTS documents_attachment_fts_gin_idx")


class Migration(migrations.Migration):
    dependencies = [
        ("search_app", "0002_rename_search_app_user_id_1b3f02_idx_search_app__user_id_a83446_idx_and_more"),
        ("approvals", "0015_rename_approvals_re_organiz_4f7f83_idx_approvals_r_organiz_39e9e2_idx_and_more"),
        ("documents", "0013_documentattachment_storage_purged_at_and_more"),
    ]

    operations = [
        migrations.RunPython(create_full_text_indexes, remove_full_text_indexes),
    ]
