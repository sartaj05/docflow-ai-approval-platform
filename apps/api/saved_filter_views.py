from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.api.serializers import SavedSearchFilterSerializer
from apps.organizations.models import Organization
from apps.search_app.models import SavedSearchFilter


class SavedSearchFilterView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def organization(self, request):
        if request.user.is_superuser:
            return Organization.objects.filter(
                pk=request.data.get("organization_id") or request.query_params.get("organization_id"),
                is_active=True,
            ).first()
        return get_user_organization(request.user)

    def get(self, request):
        organization = self.organization(request)
        filters = SavedSearchFilter.objects.filter(user=request.user, organization=organization)
        if request.user.is_superuser and request.query_params.get("include_shared") == "true":
            filters = SavedSearchFilter.objects.filter(organization=organization, is_shared=True)
        return Response(SavedSearchFilterSerializer(filters, many=True).data)

    def post(self, request):
        organization = self.organization(request)
        if not organization:
            return Response({"detail": "An active organization is required."}, status=400)
        serializer = SavedSearchFilterSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        item = serializer.save(user=request.user, organization=organization)
        return Response(SavedSearchFilterSerializer(item).data, status=201)


class SavedSearchFilterDetailView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get_object(self, request, pk):
        organization = get_user_organization(request.user)
        return SavedSearchFilter.objects.filter(
            pk=pk,
            user=request.user,
            organization=organization,
        ).first()

    def patch(self, request, pk):
        item = self.get_object(request, pk)
        if not item:
            return Response({"detail": "Saved filter not found."}, status=404)
        serializer = SavedSearchFilterSerializer(item, data=request.data, partial=True)
        serializer.is_valid(raise_exception=True)
        serializer.save()
        return Response(serializer.data)

    def delete(self, request, pk):
        item = self.get_object(request, pk)
        if not item:
            return Response({"detail": "Saved filter not found."}, status=404)
        item.delete()
        return Response(status=204)
