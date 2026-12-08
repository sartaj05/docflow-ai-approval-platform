from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.models import UserRole
from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.api.serializers import RequestDetailSerializer, RequestTemplateSerializer, RequestWriteSerializer
from apps.approvals.models import DocumentRequest, RequestStatus, RequestTemplate
from apps.approvals.services.policy_engine import apply_policy_to_request


class RequestTemplateAccessMixin:
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def organization(self, request):
        if request.user.is_superuser:
            organization_id = request.data.get("organization_id") or request.query_params.get("organization_id")
            from apps.organizations.models import Organization

            return Organization.objects.filter(pk=organization_id, is_active=True).first()
        return get_user_organization(request.user)

    def can_manage(self, request):
        return request.user.is_superuser or getattr(
            getattr(request.user, "profile", None), "role", None
        ) == UserRole.ORG_ADMIN


class RequestTemplateListView(RequestTemplateAccessMixin, APIView):
    def get(self, request):
        organization = self.organization(request)
        if not organization:
            return Response([])
        templates = RequestTemplate.objects.filter(organization=organization, is_active=True)
        return Response(RequestTemplateSerializer(templates, many=True, context={"request": request}).data)

    def post(self, request):
        if not self.can_manage(request):
            return Response({"detail": "Only organization admins can manage templates."}, status=403)
        organization = self.organization(request)
        if not organization:
            return Response({"detail": "organization_id is required for superusers."}, status=400)
        serializer = RequestTemplateSerializer(data=request.data, context={"request": request})
        serializer.is_valid(raise_exception=True)
        template = serializer.save(organization=organization, created_by=request.user)
        return Response(RequestTemplateSerializer(template, context={"request": request}).data, status=201)


class RequestTemplateDetailView(RequestTemplateAccessMixin, APIView):
    def get_template(self, request, pk):
        organization = self.organization(request)
        return RequestTemplate.objects.filter(
            pk=pk,
            organization=organization,
        ).first()

    def patch(self, request, pk):
        if not self.can_manage(request):
            return Response({"detail": "Only organization admins can manage templates."}, status=403)
        template = self.get_template(request, pk)
        if not template:
            return Response({"detail": "Template not found."}, status=404)
        serializer = RequestTemplateSerializer(
            template,
            data=request.data,
            partial=True,
            context={"request": request},
        )
        serializer.is_valid(raise_exception=True)
        serializer.save()
        return Response(serializer.data)

    def delete(self, request, pk):
        if not self.can_manage(request):
            return Response({"detail": "Only organization admins can manage templates."}, status=403)
        template = self.get_template(request, pk)
        if not template:
            return Response({"detail": "Template not found."}, status=404)
        template.is_active = False
        template.save(update_fields=["is_active", "updated_at"])
        return Response(status=204)


class RequestTemplateUseView(RequestTemplateAccessMixin, APIView):
    def post(self, request, pk):
        template = self.get_template(request, pk)
        if not template or not template.is_active:
            return Response({"detail": "Template not found."}, status=404)
        values = {
            "title": template.title,
            "category": template.category,
            "priority": template.priority,
            "description": template.description,
            "department": template.department_id,
            "workflow": template.workflow_id,
        }
        values.update({key: request.data[key] for key in values if key in request.data})
        serializer = RequestWriteSerializer(data=values, context={"request": request})
        serializer.is_valid(raise_exception=True)
        organization = self.organization(request)
        document_request = serializer.save(
            organization=organization,
            created_by=request.user,
            status=RequestStatus.DRAFT,
        )
        apply_policy_to_request(document_request)
        document_request.refresh_from_db()
        return Response(RequestDetailSerializer(document_request).data, status=201)
