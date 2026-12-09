import hashlib

from apps.documents.models import AIEvaluationRun, AIModelConfig, AIPromptTemplate


def get_active_model_config(organization):
    return AIModelConfig.objects.select_related("prompt").filter(
        organization=organization,
        is_active=True,
    ).first()


def record_ai_evaluation(*, attachment, ai_data, model_config=None, error=""):
    prompt = model_config.prompt if model_config else None
    return AIEvaluationRun.objects.create(
        attachment=attachment,
        model_config=model_config,
        prompt=prompt,
        model_version=model_config.model_name if model_config else "default",
        prompt_version=(
            f"{prompt.name}:v{prompt.version}" if prompt else "default"
        ),
        input_sha256=hashlib.sha256(
            (attachment.extracted_text or "").encode("utf-8")
        ).hexdigest(),
        output_snapshot=ai_data or {"error": error},
        status=(
            AIEvaluationRun.Status.SUCCEEDED
            if not error
            else AIEvaluationRun.Status.FAILED
        ),
        feedback=error,
    )
