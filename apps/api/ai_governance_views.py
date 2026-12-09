from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.documents.models import AIEvaluationRun, AIModelConfig, AIPromptTemplate, AIModelDriftSnapshot
from apps.documents.services.ai_feedback import compute_model_drift, record_human_feedback


def _can_manage_ai(user):
    return user.is_superuser or getattr(getattr(user, "profile", None), "role", "") in {
        "ORG_ADMIN",
        "AUDITOR",
    }


def _prompt_data(prompt):
    return {
        "id": prompt.pk,
        "name": prompt.name,
        "version": prompt.version,
        "system_prompt": prompt.system_prompt,
        "is_active": prompt.is_active,
        "created_at": prompt.created_at,
    }


def _model_data(config):
    return {
        "id": config.pk,
        "provider": config.provider,
        "model_name": config.model_name,
        "prompt_id": config.prompt_id,
        "temperature": config.temperature,
        "is_active": config.is_active,
        "created_at": config.created_at,
    }


class AIPromptTemplateView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        if not _can_manage_ai(request.user):
            return Response({"detail": "AI governance access is restricted."}, status=403)
        organization = get_user_organization(request.user)
        prompts = AIPromptTemplate.objects.filter(organization=organization)
        return Response([_prompt_data(item) for item in prompts])

    def post(self, request):
        if not _can_manage_ai(request.user):
            return Response({"detail": "AI governance access is restricted."}, status=403)
        organization = get_user_organization(request.user)
        name = str(request.data.get("name", "")).strip()
        system_prompt = str(request.data.get("system_prompt", "")).strip()
        if not name or not system_prompt:
            return Response({"detail": "name and system_prompt are required."}, status=400)
        version = int(
            request.data.get(
                "version",
                (AIPromptTemplate.objects.filter(organization=organization, name=name)
                 .order_by("-version").values_list("version", flat=True).first() or 0) + 1,
            )
        )
        prompt = AIPromptTemplate.objects.create(
            organization=organization,
            name=name,
            version=version,
            system_prompt=system_prompt,
            is_active=bool(request.data.get("is_active", False)),
            created_by=request.user,
        )
        if prompt.is_active:
            AIPromptTemplate.objects.filter(
                organization=organization,
                name=name,
            ).exclude(pk=prompt.pk).update(is_active=False)
        return Response(_prompt_data(prompt), status=201)


class AIModelConfigView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        if not _can_manage_ai(request.user):
            return Response({"detail": "AI governance access is restricted."}, status=403)
        organization = get_user_organization(request.user)
        configs = AIModelConfig.objects.filter(organization=organization)
        return Response([_model_data(item) for item in configs])

    def post(self, request):
        if not _can_manage_ai(request.user):
            return Response({"detail": "AI governance access is restricted."}, status=403)
        organization = get_user_organization(request.user)
        model_name = str(request.data.get("model_name", "")).strip()
        if not model_name:
            return Response({"detail": "model_name is required."}, status=400)
        prompt = None
        prompt_id = request.data.get("prompt_id")
        if prompt_id:
            prompt = AIPromptTemplate.objects.filter(
                pk=prompt_id,
                organization=organization,
            ).first()
            if not prompt:
                return Response({"detail": "prompt_id is not in this organization."}, status=400)
        config = AIModelConfig.objects.create(
            organization=organization,
            provider=str(request.data.get("provider", "docflow")),
            model_name=model_name,
            prompt=prompt,
            temperature=float(request.data.get("temperature", 0)),
            is_active=bool(request.data.get("is_active", False)),
            created_by=request.user,
        )
        if config.is_active:
            AIModelConfig.objects.filter(organization=organization).exclude(
                pk=config.pk
            ).update(is_active=False)
        return Response(_model_data(config), status=201)


class AIEvaluationRunView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        if not _can_manage_ai(request.user):
            return Response({"detail": "AI governance access is restricted."}, status=403)
        organization = get_user_organization(request.user)
        evaluations = AIEvaluationRun.objects.select_related(
            "attachment", "attachment__request"
        ).filter(attachment__request__organization=organization)[:100]
        return Response([
            {
                "id": item.pk,
                "attachment_id": item.attachment_id,
                "model_version": item.model_version,
                "prompt_version": item.prompt_version,
                "status": item.status,
                "score": item.score,
                "feedback": item.feedback,
                "feedback_label": item.feedback_label,
                "expected_category": item.expected_category,
                "expected_risk_level": item.expected_risk_level,
                "is_correct": item.is_correct,
                "reviewed_at": item.reviewed_at,
                "created_at": item.created_at,
            }
            for item in evaluations
        ])


class AIEvaluationFeedbackView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def post(self, request, pk):
        if not _can_manage_ai(request.user):
            return Response({"detail": "AI governance access is restricted."}, status=403)
        organization = get_user_organization(request.user)
        evaluation = AIEvaluationRun.objects.filter(
            pk=pk,
            attachment__request__organization=organization,
        ).first()
        if not evaluation:
            return Response({"detail": "Evaluation not found."}, status=404)
        score = request.data.get("score")
        if score is not None:
            try:
                score = float(score)
            except (TypeError, ValueError):
                return Response({"detail": "score must be numeric."}, status=400)
            if not 0 <= score <= 1:
                return Response({"detail": "score must be between 0 and 1."}, status=400)
        record_human_feedback(
            evaluation,
            request.user,
            score=score,
            feedback=request.data.get("feedback", ""),
            feedback_label=request.data.get("feedback_label", ""),
            expected_category=request.data.get("expected_category", ""),
            expected_risk_level=request.data.get("expected_risk_level", ""),
        )
        return Response({"id": evaluation.pk, "status": evaluation.status, "is_correct": evaluation.is_correct})


class AIModelDriftView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        if not _can_manage_ai(request.user):
            return Response({"detail": "AI governance access is restricted."}, status=403)
        organization = get_user_organization(request.user)
        model_version = request.query_params.get("model_version")
        snapshot = compute_model_drift(organization, model_version=model_version)
        return Response({
            "id": snapshot.pk,
            "model_version": snapshot.model_version,
            "evaluation_count": snapshot.evaluation_count,
            "reviewed_count": snapshot.reviewed_count,
            "disagreement_count": snapshot.disagreement_count,
            "disagreement_rate": snapshot.disagreement_rate,
            "average_score": snapshot.average_score,
            "computed_at": snapshot.computed_at,
        })
