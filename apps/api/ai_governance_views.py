from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.documents.models import AIEvaluationRun, AIModelConfig, AIPromptTemplate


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
                "created_at": item.created_at,
            }
            for item in evaluations
        ])
